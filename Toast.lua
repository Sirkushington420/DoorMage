-- Toast.lua: one line at the top of the screen with an optional button, plus the alert sound.
local _, ns = ...

local UI = ns.UI
local C = UI.C

local toast = CreateFrame("Frame", "DoorMageToast", UIParent)
toast:SetSize(410, 68)
toast:SetPoint("TOP", 0, -140)
toast:SetFrameStrata("DIALOG")
toast:EnableMouse(true)
toast:Hide()
UI.Slice(toast, "glow", "BACKGROUND", -8, 50, 28):Color(0, 0, 0, 0.8)
UI.Slice(toast, "round", "BACKGROUND", -7, 14):Color(C.bg)
UI.Slice(toast, "ring", "BORDER", 0, 14):Color(C.violet)
local halo = UI.Picture(toast, "radial", 130, 130, "BACKGROUND", -5)
halo:SetPoint("CENTER", toast, "LEFT", 38, 0)
halo:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.6)
local logo = UI.Picture(toast, "logo-m", 46, 46, "ARTWORK", 1)
logo:SetPoint("LEFT", 14, 0)

local title = UI.Line(toast, 14, "bold", "text", 212)
title:SetPoint("TOPLEFT", 72, -16)
local text = UI.Line(toast, 12, "regular", "muted", 212)
text:SetPoint("TOPLEFT", 72, -36)
local close = UI.IconButton(toast, "x", 26, { onClick = function() toast:Hide() end })
close:SetPoint("RIGHT", -10, 0)
local action = UI.Button(toast, { text = "", kind = "primary", w = 76, h = 32, size = 13 })
action:SetPoint("RIGHT", close, "LEFT", -6, 0)

local token = 0
ns.toast = { frame = toast, title = title, text = text, action = action }

-- A new toast replaces the old one: only the latest news matters.
function ns.Toast(head, line, label, fn)
  token = token + 1
  local mine = token
  title:SetText(head)
  text:SetText(line or "")
  -- Without a button the words may use its space.
  title:SetWidth(fn and 212 or 294)
  text:SetWidth(fn and 212 or 294)
  action:SetShown(fn ~= nil)
  if fn then
    action:SetWidth(#label > 7 and 104 or 76)
    title:SetWidth(#label > 7 and 184 or 212)
    text:SetWidth(#label > 7 and 184 or 212)
    action:Label(label)
    action:SetScript("OnClick", function() toast:Hide() fn() end)
  end
  toast:Show()
  toast.glide = 0
  UI.Glide(toast, 1, 0.18, function(v) -- drops in from above
    toast:SetAlpha(v)
    toast:ClearAllPoints()
    toast:SetPoint("TOP", 0, -140 + 14 * (1 - v))
  end)
  C_Timer.After(25, function() if token == mine then toast:Hide() end end)
end

function ns.Alert()
  if ns.db.sound then PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master") end
  if FlashClientIcon then FlashClientIcon() end -- taskbar, for when you are tabbed out
end

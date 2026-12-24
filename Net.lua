-- Net.lua: how customers and mages find and message each other.
--
-- Live Forever servers drop addon messages sent to custom channels: the send
-- "succeeds" and nothing arrives. So the hidden channel is only a meeting
-- point. When someone joins, everyone inside sees the join notice and
-- introduces itself with a hidden whisper. All real traffic is whispers.
-- Only on-duty mages and customers with the window open are in the channel.
--
-- Message format: PROTOCOL;OPCODE;field;field...
--   Q                                                any mage on duty?
--   B   level;map;cities;water;food;buff;scroll;travels;
--       feePortal;feeWater;feeFood;feeBuff;ahead;minutes;paused      mage on duty
--   U   id;city;seconds;free;fee;map                 portal bus (free = 0: no bus)
--   X                                                mage went off duty
--   O   id;city;water;food;buff;crew;map;resting;group;bus;quote     order
--   K   id                                           order no longer open
--   A   id;fee;scroll;travels;ahead;minutes          mage accepts at this price
--   M   id;index;name                                party member, sent before C
--   C   id;fee;map;x;y;resting;group                 customer confirms
--   P   id;map;x;y;resting                           customer position
--   W   id;map;x;y                                   mage position
--   S   id;step;number;minutes                       mage progress
--   N   id;reason                                    decline or cancel
local _, ns = ...

ns.handlers = {}
ns.seen = { joins = 0, lists = 0, messages = 0 } -- shown by /door test
local queue = {}

local function Split(text)
  local out = {}
  for field in (text .. ";"):gmatch("([^;]*);") do out[#out + 1] = field end
  return out
end

local function Join(op, ...)
  local out = { ns.PROTOCOL, op }
  for i = 1, select("#", ...) do
    out[#out + 1] = (tostring((select(i, ...))):gsub("[;|%c]", ""))
  end
  return table.concat(out, ";")
end

---------------------------------------------------------------- the meeting channel
local reasons = {} -- why we are in the channel: duty, window, order
local joinedAt

function ns.ChannelIndex()
  local index = GetChannelName(ns.CHANNEL)
  if index and index > 0 then return index end
end

function ns.UpdateNet()
  if not ns.netReady then return end
  if next(reasons) then
    if ns.ChannelIndex() then return end
    joinedAt = GetTime()
    JoinTemporaryChannel(ns.CHANNEL)
    C_Timer.After(3, function()
      if ns.ChannelIndex() or not next(reasons) then return end
      if not ns.warnedChannel then
        ns.warnedChannel = true
        ns.Print("Could not join the DoorMage channel. You may be in 10 chat channels already: leave one, then reopen the window. Guildmates still work.")
      end
    end)
  elseif ns.ChannelIndex() then
    LeaveChannelByName(ns.CHANNEL)
  end
end

function ns.WantNet(reason, wanted)
  reasons[reason] = wanted or nil
  ns.UpdateNet()
end

-- Ask the server for the member list and greet everyone on it. Only a backup:
-- it matters when join notices are switched off in the channel.
function ns.AskAround()
  if IsInGuild() then ns.SendGuild("Q") end
  if ns.ChannelIndex() and ListChannelByName then ListChannelByName(ns.CHANNEL) end
end

local function IsOurChannel(fullName, baseName)
  fullName, baseName = ns.Safe(fullName), ns.Safe(baseName)
  local want = ns.CHANNEL:lower()
  if type(baseName) == "string" and baseName:lower() == want then return true end
  return type(fullName) == "string" and fullName:lower():find(want, 1, true) ~= nil
end

local function Greet(name)
  if not name or ns.SameName(name, ns.Me()) or ns.IsBlocked(name) then return end
  ns.Fire("PEER_JOINED", name)
end

ns.Event("CHAT_MSG_CHANNEL_JOIN", function(_, name, _, channel, _, _, _, _, base)
  if not IsOurChannel(channel, base) then return end
  ns.seen.joins = ns.seen.joins + 1
  Greet(ns.NormalizeName(name))
end)

ns.Event("CHAT_MSG_CHANNEL_LEAVE", function(_, name, _, channel, _, _, _, _, base)
  if IsOurChannel(channel, base) then ns.Fire("PEER_LEFT", ns.NormalizeName(name)) end
end)

-- "*Owner Name, @Moderator Name, Plain Name", possibly wrapped in links.
function ns.ParseMembers(text)
  local out = {}
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
  for part in (text .. ","):gmatch("([^,]*),") do
    local name = ns.NormalizeName((part:gsub("[%[%]%*@#]", "")))
    if name then out[#out + 1] = name end
  end
  return out
end

ns.Event("CHAT_MSG_CHANNEL_LIST", function(text, _, _, channel, _, _, _, _, base)
  text = ns.Safe(text)
  if not text or not IsOurChannel(channel, base) then return end
  ns.seen.lists = ns.seen.lists + 1
  for i, name in ipairs(ns.ParseMembers(text)) do
    if i > 40 then break end
    Greet(name)
  end
end)

---------------------------------------------------------------- sending
local THROTTLED, CHANNEL_THROTTLED, LOCKDOWN, OFFLINE = 3, 8, 11, 12
local recent = {} -- people we whispered, to recognise "No player named" replies

local function SendNow(entry)
  -- The result moved from second to first return value, so read the last one.
  local result = select(-1, C_ChatInfo.SendAddonMessage(ns.PREFIX, entry.text, entry.chat, entry.target))
  if result == true or result == nil then result = 0 end
  if result == false then result = 9 end
  ns.lastSend = result
  if entry.target then recent[entry.target:lower()] = GetTime() end
  return result
end

local function Flush()
  local now, i, sent = GetTime(), 1, 0
  while i <= #queue and sent < 10 do
    local entry = queue[i]
    if now > entry.expires then
      table.remove(queue, i)
    else
      local result = SendNow(entry)
      sent = sent + 1
      if result == LOCKDOWN then return end -- inside an instance: keep it for later
      if result == THROTTLED or result == CHANNEL_THROTTLED then return end
      table.remove(queue, i)
      if result == OFFLINE and entry.target then ns.Fire("PEER_LEFT", entry.target) end
    end
  end
end

ns.On("TICK", function() if #queue > 0 then Flush() end end)

local TTL = { Q = 10, B = 10, U = 10, P = 10, W = 10, X = 10 } -- everything else stays useful longer

local function Push(op, text, chat, target)
  local entry = { text = text, chat = chat, target = target, expires = GetTime() + (TTL[op] or 120), order = not TTL[op] }
  -- Order messages overtake presence messages but keep their own sequence.
  local at = #queue + 1
  if entry.order then
    while at > 1 and not queue[at - 1].order do at = at - 1 end
  end
  table.insert(queue, at, entry)
  -- Send short bursts at once, spread the rest over the next seconds.
  if entry.order or #queue <= 5 then Flush() end
end

function ns.Send(target, op, ...)
  if not target or ns.SameName(target, ns.Me()) then return end
  Push(op, Join(op, ...), "WHISPER", target)
end

function ns.SendGuild(op, ...)
  if IsInGuild() then Push(op, Join(op, ...), "GUILD") end
end

---------------------------------------------------------------- receiving
ns.Event("CHAT_MSG_ADDON", function(prefix, text, _, sender)
  if ns.Safe(prefix) ~= ns.PREFIX then return end
  text, sender = ns.Safe(text), ns.NormalizeName(sender)
  if not text or not sender or ns.SameName(sender, ns.Me()) or ns.IsBlocked(sender) then return end
  ns.seen.messages = ns.seen.messages + 1
  local f = Split(text)
  if f[1] ~= ns.PROTOCOL then return end
  local handler = ns.handlers[f[2]]
  if not handler then return end
  table.remove(f, 1)
  table.remove(f, 1)
  handler(sender, f)
end)

---------------------------------------------------------------- offline replies and chat noise
local function OfflineName(text)
  text = ns.Safe(text)
  if type(text) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return nil end
  local pattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
  local name = ns.NormalizeName(text:match(pattern))
  if name and recent[name:lower()] and GetTime() - recent[name:lower()] < 5 then return name end
end

ns.Event("CHAT_MSG_SYSTEM", function(text)
  local name = OfflineName(text)
  if name then ns.Fire("PEER_LEFT", name) end
end)

local function Filter(event, fn)
  local add = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if add then pcall(add, event, fn) end
end
local function HideOurChannel(_, _, _, _, _, channel, _, _, _, _, base)
  return IsOurChannel(channel, base)
end
for _, event in ipairs({ "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL_LIST", "CHAT_MSG_CHANNEL_NOTICE" }) do
  Filter(event, HideOurChannel)
end
Filter("CHAT_MSG_SYSTEM", function(_, _, text) return OfflineName(text) ~= nil end)

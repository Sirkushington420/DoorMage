local results = {}
local function reset() World.timers, World.clients, World.channel, World.log = {}, {}, {}, {} World.channelNotices, World.channelFull, World.closeFirst, World.whispers, World.dropped = true, false, false, 0, 0 end
local function eq(a, b, what) if a ~= b then error((what or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function ok(v, what) if not v then error(what or "failed", 2) end end
local function test(name, fn) reset() local good, err = xpcall(fn, function(e) return e .. "\n" .. debug.traceback("", 2):sub(1, 900) end) table.insert(results, { name, good, err }) end

local ALL = { 1459, 1460, 1461, 10156, 5504, 5505, 5506, 6127, 10138, 587, 597, 990, 6129, 10144, 10059, 11416, 3561, 3562 }
local function mage(o) o = o or {} return NewClient({ first = o.first or "Merla", last = o.last or "Frost", class = "MAGE", level = 42, spells = o.spells or ALL,
  items = o.items or { [17032] = 3, [17031] = 3, [213548] = 2 }, map = o.map or 1, resting = o.resting, x = .1, y = .1, guild = o.guild, senderRealm = o.senderRealm }) end
local function rider(o) o = o or {} return NewClient({ first = o.first or "Oro", last = o.last or "Sen", level = o.level or 36, map = o.map or 3, x = .5, y = .3, resting = o.resting, guild = o.guild, noRegional = o.noRegional, faction = o.faction }) end
local function start(...) for _, c in ipairs({ ... }) do c.load(FILES) end World.advance(12) end
local function duty(m, p, w, f) m.ns.db.fees = { portal = p or 0, water = w or 0, food = f or 0, buff = 0, seat = 0 } m.g.SlashCmdList.DOORMAGE("duty") World.advance(1) end
local function open(c) c.g.SlashCmdList.DOORMAGE("") World.advance(2) end
local function basket(c, city, water, food) c.ns.SetBasket({ city = city, water = water, food = food }) end
local function untilStep(m, step, max) for _ = 1, max or 12 do if m.step() == step then return end m.press() World.advance(1) end error("never reached " .. step .. ", stuck at " .. tostring(m.step())) end

test("full order: water + food + portal, mage scrolls in, paid", function()
  local m, r = mage({ resting = true }), rider({ resting = true })
  start(m, r) duty(m, 10000, 2000, 1000) open(r)
  ok(r.ns.mages["merla frost"], "customer sees the mage")
  basket(r, "SW", 2, 1)
  r.ns.PlaceOrder("Merla Frost") World.advance(1)
  eq(#m.ns.requests, 1, "requests") eq(m.ns.requests[1].fee, 15000, "fee")
  m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  eq(r.ns.order.state, "CONFIRMED") eq(m.step(), "CONJURE")
  m.press() m.press() m.press() World.advance(1)
  eq(m.conjured, 3, "conjure casts") eq(m.step(), "INVITE")
  m.press() World.advance(1) eq(m.lastInvite, "Oro Sen") eq(m.step(), "SCROLL")
  m.press() World.advance(1) ok(m.scrolled) eq(m.step(), "TRADE")
  eq(r.ns.order.step, "TRADE", "customer view")
  m.press() World.advance(1) eq(m.step(), "FILL")
  m.press() World.advance(1) eq(m.step(), "WAITPAY") ok(not m.g.DoorMageStepButton.enabled)
  r.pay(15000) World.advance(1) m.completeTrade() World.advance(1)
  eq(r.count(8077), 40, "water") eq(r.count(8075), 20, "food") eq(m.money, 15000)
  eq(m.step(), "PORTAL") m.press() World.advance(1)
  eq(m.lastCast, 10059) eq(m.step(), "WAITPORTAL") eq(#m.party, 2, "still grouped for the portal")
  r.map, r.x = 2, .4 World.advance(2) eq(m.step(), "FINISH")
  m.press() World.advance(1)
  eq(m.ns.job, nil) eq(r.ns.order, nil) eq(#m.party, 0, "left group") eq(m.ns.db.stats.copper, 15000) eq(m.ns.db.stats.orders, 1)
  eq(World.dropped, 0, "nothing sent to the channel")
  m.g.SlashCmdList.DOORMAGE("test") ok(m.ns.seen.joins == 1 and m.ns.seen.messages > 0) ok(m.said("Portal Stormwind: Portal: Stormwind (known)"))
end)

test("trade closes before the complete message", function()
  World.closeFirst = true
  local m, r = mage({ resting = true }), rider({ resting = true }) start(m, r) duty(m, 0, 500, 0) open(r) basket(r, nil, 1, 0)
  World.closeFirst = true
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  untilStep(m, "WAITPAY") r.pay(500) m.completeTrade() World.advance(1)
  eq(m.step(), "FINISH") eq(m.ns.job.drops[1].paid, 500)
end)

test("portal only for tips skips the trade", function()
  local m, r = mage({ map = 3 }), rider() start(m, r) m.x, m.y = .5, .3 duty(m) open(r) basket(r, "IF", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  eq(m.step(), "INVITE") m.press() World.advance(1) eq(m.step(), "PORTAL") m.press() eq(m.lastCast, 11416) World.advance(1) eq(m.step(), "WAITPORTAL")
  World.advance(61) eq(m.step(), "FINISH", "portal ran out")
end)

test("paid portal needs payment first", function()
  local m, r = mage({ map = 3 }), rider() start(m, r) m.x, m.y = .5, .3 duty(m, 5000) open(r) basket(r, "IF", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  m.press() World.advance(1) eq(m.step(), "TRADE") m.press() World.advance(1) eq(m.step(), "WAITPAY") ok(r.said("Agreed price: 50s"))
  r.pay(5000) m.completeTrade() World.advance(1) eq(m.step(), "PORTAL")
end)

test("customer in Stormwind: teleport is offered, then waypoint", function()
  local m, r = mage({ map = 3 }), rider({ map = 2 }) start(m, r) duty(m) open(r) basket(r, "IF", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) m.press() World.advance(1)
  eq(m.step(), "TELEPORT") m.press() World.advance(1) eq(m.lastCast, 3561) eq(m.step(), "TRAVEL") m.press() eq(m.waypoint.m, 2)
  m.x, m.y = r.x, r.y World.advance(2) eq(m.step(), "PORTAL")
end)

test("no scroll use when the customer is not resting", function()
  local m, r = mage({ resting = true }), rider({ resting = false }) start(m, r) duty(m) open(r) basket(r, "IF", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) m.press() World.advance(1)
  eq(m.step(), "TRAVEL") ok(r.said("wait inside an inn"))
  r.resting = true World.advance(8) eq(m.step(), "SCROLL", "after resting")
end)

test("ask every mage: two offers, loser is told", function()
  local a, b, r = mage(), mage({ first = "Zed", last = "Ice" }), rider() start(a, b, r) duty(a, 9000) duty(b, 4000) open(r) basket(r, "SW", 0, 0)
  r.ns.PlaceOrder(nil) World.advance(1) eq(#a.ns.requests, 1) eq(#b.ns.requests, 1)
  a.ns.TakeRequest(a.ns.requests[1]) b.ns.TakeRequest(b.ns.requests[1]) World.advance(1)
  eq(r.ns.order.state, "OPEN") ok(r.ns.order.offers["zed ice"]) r.ns.ConfirmOffer("Zed Ice") World.advance(1)
  eq(b.ns.job.who, "Oro Sen") eq(a.ns.job, nil) eq(#a.ns.requests, 0)
end)

test("a raised price needs a second yes", function()
  local m, r = mage(), rider() start(m, r) duty(m, 1000) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder("Merla Frost") World.advance(1)
  m.ns.db.fees.portal = 90000 m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  eq(r.ns.order.state, "OPEN") eq(m.ns.job, nil) r.ns.ConfirmOffer("Merla Frost") World.advance(1) eq(m.ns.job.fee, 90000)
end)

test("cancels both ways, offline and no answer", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) r.ns.CancelOrder() World.advance(6) eq(#m.ns.requests, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) r.ns.CancelOrder() World.advance(6) eq(m.ns.job, nil)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) m.ns.DropJob() World.advance(6) eq(r.ns.order, nil)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.DropRequest(m.ns.requests[1]) World.advance(6) eq(r.ns.order, nil) ok(r.said("cannot take it right now"))
  r.ns.PlaceOrder("Merla Frost") World.advance(70) eq(r.ns.order, nil) ok(r.said("No answer"))
  m.offline = true World.advance(6) r.ns.PlaceOrder("Merla Frost") World.advance(1) eq(r.ns.mages["merla frost"], nil, "offline mage removed")
end)

test("join notices off: member list backup finds the mage", function()
  local m, r = mage(), rider() start(m, r) World.channelNotices = false duty(m) open(r) eq(next(r.ns.mages), nil) World.advance(5) ok(r.ns.mages["merla frost"])
end)

test("channel full: guild still works", function()
  local m, r = mage({ guild = "D" }), rider({ guild = "D" }) start(m, r) World.channelFull = true duty(m) open(r) World.advance(3) ok(r.ns.mages["merla frost"]) ok(r.said("Could not join"))
end)

test("mage who comes on duty later appears; off duty disappears", function()
  local m, r = mage(), rider() start(m, r) open(r) eq(next(r.ns.mages), nil) duty(m) World.advance(2) ok(r.ns.mages["merla frost"])
  m.ns.SetDuty(false) World.advance(1) eq(next(r.ns.mages), nil)
end)

test("window closed: leaves the channel", function()
  local m, r = mage(), rider() start(m, r) open(r) eq(#World.channel, 1) open(r) World.advance(40) eq(#World.channel, 0)
end)

test("chat request without the addon", function()
  local m, r = mage({ map = 3 }), rider() start(m, r) duty(m, 5000)
  m.fire("CHAT_MSG_CHANNEL", "LF port to SW pls", "Oro Sen") eq(#m.ns.requests, 1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  ok(m.chat[1]:find("Portal: Stormwind for 50s", 1, true), m.chat[1]) eq(m.step(), "INVITE") m.press() World.advance(1) eq(m.ns.job.drops[1].level, 36) eq(m.step(), "TRAVEL") ok(m.ns.job.state.yards)
end)

test("names: realm suffix, hyphen form, no RegionalUniqueNames", function()
  local m, r = mage({ senderRealm = true }), rider({ noRegional = true }) start(m, r) duty(m) open(r) ok(r.ns.mages["merla frost"], "realm suffix")
  local n = r.ns.NormalizeName eq(n("Merla-Frost"), "Merla Frost") eq(n("Merla Frost-CAMWOWEU4"), "Merla Frost") eq(n("Merla-Frost-X"), "Merla Frost") eq(n("  Merla Frost "), "Merla Frost")
end)

test("bad messages are ignored", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r)
  for _, t in ipairs({ "", ";", "2", "2;O", "2;O;abc;SW;1;1;0;20m;1;1;0;0;0", "2;O;123;XX;0;0;0;20m;1;1;0;0;0", "2;O;123;SW;6;6;0;20m;1;1;0;0;0", "2;O;123;SW;1;1;0;20m,20m,20m,20m,20m,20m;1;1;0;0;0", "2;O;123;SW;1;1;0;abc;1;1;0;0;0",
    "2;O;123;SW;0;0;0;20m;1;1;0;77;0", "2;O;124;SW;-1;99999;0;20m;1;1;0;0;0", "2;C;123;0", "2;S;1;DONE", "2;S", "2;P", "2;A", "2;B;x", "2;U;1;SW;5;4;0;1", "2;U", "2;W;1;nan;inf;-1", "2;M;1;2;X", "2;M", "1;O;1", "9;O;1", "2;N", "2;K", "2;C;;;;;" }) do
    m.fire("CHAT_MSG_ADDON", "DoorMage", t, "WHISPER", "Evil Guy") r.fire("CHAT_MSG_ADDON", "DoorMage", t, "WHISPER", "Evil Guy") end
  eq(m.ns.job, nil) for _, q in ipairs(m.ns.requests) do ok(q.water + q.food <= 6) end eq(r.ns.order, nil)
  r.fire("CHAT_MSG_ADDON", "DoorMage", "2;B;60;1;SW;7;7;1;1;1;-5;0;0;0;0;0;0", "WHISPER", "Evil Guy") eq(r.ns.mages["evil guy"], nil, "negative fee")
end)

test("a stranger can't hijack an order", function()
  local m, r = mage(), rider() start(m, r) duty(m, 1000) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder("Merla Frost") World.advance(1) local id = r.ns.order.id
  r.fire("CHAT_MSG_ADDON", "DoorMage", "2;A;" .. id .. ";0;0;0;0;0", "WHISPER", "Evil Guy") eq(r.ns.order.state, "OPEN")
  r.fire("CHAT_MSG_ADDON", "DoorMage", "2;N;" .. id .. ";x", "WHISPER", "Evil Guy") ok(r.ns.order)
  m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) r.fire("CHAT_MSG_ADDON", "DoorMage", "2;S;" .. id .. ";DONE", "WHISPER", "Evil Guy") ok(r.ns.order)
end)

test("combat: bar hides and comes back, no protected calls", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 1, 0) r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1)
  ok(m.g.DoorMageBar.shown) m.fire("PLAYER_REGEN_DISABLED") m.combat = true m.addStack(8077) World.advance(5) ok(not m.g.DoorMageBar.shown)
  m.combat = false m.fire("PLAYER_REGEN_ENABLED") World.advance(1) ok(m.g.DoorMageBar.shown)
end)

test("instance lockdown: messages wait and arrive later", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder("Merla Frost") World.advance(1)
  m.lockdown = true m.ns.TakeRequest(m.ns.requests[1]) World.advance(20) eq(r.ns.order.state, "OPEN") m.lockdown = false World.advance(3) eq(r.ns.order.state, "CONFIRMED")
end)

test("no rune: portal not offered; customer below water rank gets the right item", function()
  local m, r = mage({ items = { [17032] = 0, [17031] = 0, [213548] = 0 } }), rider({ level = 16 }) start(m, r) duty(m) open(r)
  eq(next(r.ns.mages["merla frost"].cities), nil) eq(m.ns.BestGoods("water", 16).item, 2136) eq(m.ns.BestGoods("water", 60).item, 8077)
end)

test("wrong trade partner is not counted", function()
  local m, r, x = mage({ map = 3 }), rider(), rider({ first = "Bob", last = "Other" }) start(m, r, x) m.x, m.y = .5, .3 duty(m, 5000) open(r) basket(r, "IF", 0, 0)
  r.ns.PlaceOrder("Merla Frost") World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) m.press() World.advance(1)
  m.trade, x.trade = { mine = {}, other = x, gold = 0 }, { mine = {}, other = m, gold = 7 } m.fire("TRADE_SHOW") World.advance(1) eq(m.step(), "TRADE") m.completeTrade() World.advance(1) eq(m.ns.job.drops[1].paid, 0) eq(m.step(), "TRADE")
end)

test("every window state draws; every button works", function()
  local m, r = mage(), rider() start(m, r) duty(m, 100, 100, 100) open(r) open(m)
  m.fire("CHAT_MSG_WHISPER", "2 stacks of water |Hitem:1|h[x]|h please", "Oro Sen") World.advance(1)
  ok(not m.ns.requests[1].text:find("|", 1, true), "escape codes stripped")
  for _, c in ipairs({ m, r }) do for i = 1, #c.widgets do local w = c.widgets[i]
    if w.kind == "Button" and w.scripts.OnEnter then w.scripts.OnEnter(w) World.advance(.2) w.scripts.OnLeave(w) end
    if w.kind == "Button" and w.scripts.OnClick and w.enabled and w:IsVisible() then w.scripts.OnClick(w, "LeftButton") end World.advance(.1) end end
  m.g.SlashCmdList.DOORMAGE("test") r.g.SlashCmdList.DOORMAGE("test") for _, cmd in ipairs({ "chat", "block Bob Other", "unblock Bob Other", "block", "help" }) do r.g.SlashCmdList.DOORMAGE(cmd) end
end)

test("blocked player gets nothing", function()
  local m, r = mage(), rider() start(m, r) m.g.SlashCmdList.DOORMAGE("block Oro Sen") duty(m) open(r) World.advance(6) eq(next(r.ns.mages), nil)
end)

test("crowd: 12 mages, 40 customers, order still lands fast", function()
  local ms, rs = {}, {}
  for i = 1, 12 do ms[i] = mage({ first = "Mage" .. string.char(64 + i), last = "Frost" }) end
  for i = 1, 40 do rs[i] = rider({ first = "Rider" .. string.char(64 + math.ceil(i / 26)) .. string.char(65 + i % 26), last = "Sen" }) end
  for _, c in ipairs(ms) do c.load(FILES) end for _, c in ipairs(rs) do c.load(FILES) end World.advance(12)
  for _, m in ipairs(ms) do duty(m, 1000) end for _, r in ipairs(rs) do open(r) end World.advance(20)
  for i, r in ipairs(rs) do local n = 0 for _ in pairs(r.ns.mages) do n = n + 1 end eq(n, 12, "rider " .. i .. " sees mages") end
  local before = World.whispers for _, m in ipairs(ms) do m.map = 2 end World.advance(16)
  basket(rs[1], "SW", 0, 0) rs[1].ns.PlaceOrder("MageA Frost") World.advance(1) eq(#ms[1].ns.requests, 1)
  ms[1].ns.TakeRequest(ms[1].ns.requests[1]) World.advance(1) eq(rs[1].ns.order.state, "CONFIRMED")
  CROWD = World.whispers
end)

---------------------------------------------------------------- 0.2
local function order(r, m, i) r.ns.PlaceOrder(m.full) World.advance(1) m.ns.TakeRequest(m.ns.requests[i or #m.ns.requests]) World.advance(1) end
local function click(c, label) for _, w in ipairs(c.widgets or {}) do end
  for _, w in ipairs(c.g and c.widgets) do if w.kind == "Button" and w.text and w.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == label and w:IsVisible() and w.enabled and w.scripts.OnClick then w.scripts.OnClick(w) World.advance(.2) return end end
  error("no button " .. label, 2) end
local function toast(c) local t = c.ns.toast ok(t.frame.shown, "toast is up") return t end
local function doTrade(m, r, copper) if m.step() == "TRADE" then m.press() World.advance(1) end if m.step() == "FILL" then m.press() World.advance(1) end
  eq(m.step(), "WAITPAY") if copper then r.pay(copper) end m.completeTrade() World.advance(1) end

test("Arcane Intellect: price, right rank for the level, then portal", function()
  local m, r = mage({ map = 3 }), rider({ level = 16 }) start(m, r) m.x, m.y = .5, .3 duty(m, 1000) m.ns.db.fees.buff = 500 m.ns.BeaconSoon = nil World.advance(20) open(r)
  r.ns.SetBasket({ city = "SW", buff = true }) order(r, m) eq(m.ns.job.fee, 1500) m.press() World.advance(1) doTrade(m, r, 1500)
  eq(m.step(), "BUFF") m.press() World.advance(1) eq(r.buffs[1], 1460, "rank 2 for level 16") eq(#r.buffs, 1) eq(m.step(), "PORTAL")
end)

test("buff alone for a tip", function()
  local m, r = mage({ map = 3 }), rider({ level = 3 }) start(m, r) m.x, m.y = .5, .3 duty(m) open(r) r.ns.SetBasket({ buff = true }) order(r, m) m.press() World.advance(1)
  eq(m.step(), "BUFF") m.press() World.advance(1) eq(r.buffs[1], 1459) eq(m.step(), "FINISH") m.press() eq(m.ns.job, nil)
end)

test("party order: everyone gets the right rank, no water for warriors, one payer", function()
  local m = mage({ map = 3 }) local r, p, w = rider(), rider({ first = "Pri", last = "Est", level = 44 }), rider({ first = "War", last = "Rior", level = 20 }) p.class, w.class = "PRIEST", "WARRIOR"
  start(m, r, p, w) m.x, m.y = .5, .3 duty(m, 0, 100, 10) m.ns.db.fees.buff = 1 World.advance(20) MakeParty(r, p, w) open(r)
  r.ns.SetBasket({ water = 2, food = 1, buff = true, party = true }) order(r, m)
  eq(m.ns.job.fee, 2 * 100 + 3 * 10 + 1, "one water drinker: the rogue payer and the warrior get none") eq(#m.ns.job.drops, 3)
  untilStep(m, "WAITINVITE") ok(not m.g.DoorMageStepButton.enabled) eq(r.ns.order.step, "INVITEME") eq(r.ns.OrderAction(r.ns.order), "Invite mage") click(r, "Invite mage") World.advance(1)
  eq(#r.party, 4) eq(m.step(), "TRADE")
  doTrade(m, r, 231) doTrade(m, p) eq(m.step(), "BUFF") m.press() World.advance(1) doTrade(m, w)
  eq(r.count(8075), 20) eq(r.count(8077), 0) eq(p.count(8077), 40) eq(p.count(8075), 20) eq(w.count(1114), 20) eq(w.count(2136), 0) eq(p.buffs[1], 10156) eq(#r.buffs + #w.buffs, 0)
  eq(m.step(), "FINISH") m.press() World.advance(1) eq(#r.party, 3, "mage leaves, party stays") eq(#m.party, 0) eq(m.ns.db.stats.copper, 231) eq(r.ns.order, nil)
end)

test("full party: food by targeting, portal refused", function()
  local m = mage({ map = 3 }) local g = { rider() } for i, n in ipairs({ "Aa", "Bb", "Cc", "Dd" }) do g[i + 1] = rider({ first = n, last = "Full" }) end
  start(m, unpack(g)) m.x, m.y = .1, .1 duty(m) MakeParty(unpack(g)) local r = g[1] open(r)
  basket(r, "SW", 0, 0) r.ns.PlaceOrder(m.full) eq(r.ns.order, nil) ok(r.said("group is full"))
  r.ns.SetBasket({ food = 1, party = true }) order(r, m) eq(#m.ns.job.drops, 5) untilStep(m, "TRAVEL") m.x, m.y = r.x, r.y World.advance(6) eq(m.step(), "TARGET")
  for i = 1, 5 do eq(m.step(), "TARGET", "member " .. i) m.press() World.advance(1) doTrade(m, m.target) end
  for i = 1, 5 do eq(g[i].count(8075), 20) end eq(m.step(), "FINISH") m.press() World.advance(1) eq(#r.party, 5) eq(r.ns.order, nil)
end)

test("grouped customer who is not the leader is told what to do", function()
  local m, r, lead = mage(), rider(), rider({ first = "Lea", last = "Der" }) start(m, r, lead) duty(m) MakeParty(lead, r) open(r) basket(r, "SW", 0, 0) order(r, m)
  eq(m.step(), "WAITINVITE") click(r, "Invite mage") ok(r.said("Ask your group leader to invite Merla Frost")) lead.g.C_PartyInfo.InviteUnit(m.full) World.advance(1) eq(m.step(), "TRAVEL")
end)

test("mage who stays put: customer gets the way and the distance", function()
  local m, r = mage({ map = 4 }), rider({ map = 3 }) start(m, r) m.ns.db.travels = false duty(m) open(r) basket(r, "SW", 0, 0) order(r, m) m.press() World.advance(6)
  eq(m.step(), "WAITCOME") eq(r.ns.order.step, "COME") ok(r.ns.OrderStatus(r.ns.order):find("Go to Ironforge (10, 10), ", 1, true), r.ns.OrderStatus(r.ns.order)) click(r, "Show the way") eq(r.waypoint.m, 4)
  r.map, r.x, r.y = 4, .1, .1 World.advance(2) eq(m.step(), "PORTAL")
end)

test("live tracking: the distance shrinks as the mage comes closer", function()
  local m, r = mage({ map = 3 }), rider({ map = 3 }) start(m, r) duty(m) open(r) basket(r, "SW", 0, 0) order(r, m) m.press() World.advance(6)
  local a = tonumber(r.ns.OrderStatus(r.ns.order):match("(%d+) yards")) m.x, m.y = .45, .3 World.advance(6) local b = tonumber(r.ns.OrderStatus(r.ns.order):match("(%d+) yards"))
  ok(a and b and b < a, tostring(a) .. " then " .. tostring(b)) eq(b, 150) m.map = 9 World.advance(6) ok(r.ns.OrderStatus(r.ns.order):find("now in Zone9", 1, true), "other continent")
end)

test("queue: second customer waits, sees the number, starts by itself", function()
  local m, a, b, c = mage({ map = 3 }), rider(), rider({ first = "Two", last = "Nd" }), rider({ first = "Thr", last = "Ee" }) start(m, a, b, c) m.x, m.y = .5, .3 duty(m)
  for _, r in ipairs({ a, b, c }) do open(r) basket(r, "SW", 0, 0) order(r, m) end
  eq(m.ns.job.who, a.full) eq(#m.ns.queue, 2) eq(b.ns.order.step, "QUEUED") eq(c.ns.order.ahead, 2) eq(c.ns.OrderStatus(c.ns.order), "2 ahead of you, about 8 min.")
  b.ns.CancelOrder() World.advance(1) eq(#m.ns.queue, 1) eq(c.ns.order.ahead, 1, "moved up")
  untilStep(m, "WAITPORTAL") a.map = 2 World.advance(2) m.press() World.advance(1) eq(m.ns.job.who, c.full) eq(#m.ns.queue, 0) eq(m.step(), "INVITE") eq(c.ns.order.step, "INVITE") eq(#a.party, 0)
  open(a) open(a) World.advance(16) eq(a.ns.mages["merla frost"].ahead, 1)
end)

test("queue limit and dropping from the queue", function()
  local m = mage() local rs = {} for i = 1, 7 do rs[i] = rider({ first = "R" .. string.char(96 + i), last = "Q" }) end start(m, unpack(rs)) duty(m)
  for i = 1, 6 do open(rs[i]) basket(rs[i], "SW", 0, 0) order(rs[i], m) end eq(#m.ns.queue, 5)
  open(rs[7]) basket(rs[7], "SW", 0, 0) rs[7].ns.PlaceOrder(m.full) World.advance(1) m.ns.TakeRequest(m.ns.requests[1]) ok(m.said("queue is full")) eq(#m.ns.requests, 1)
  m.ns.DropQueued(m.ns.queue[2]) World.advance(1) eq(rs[3].ns.order, nil) eq(#m.ns.queue, 4) eq(rs[6].ns.order.ahead, 4)
end)

test("bus: seats, chat passenger, payment, departure, everyone done", function()
  local m, a, b, c = mage({ map = 3 }), rider(), rider({ first = "Two", last = "Nd" }), rider({ first = "Thr", last = "Ee" }) start(m, a, b, c) m.x, m.y = .5, .3 a.x, b.x, c.x = .9, .5, .5
  duty(m, 9000) m.ns.db.fees.seat = 2500 open(a) open(b) m.ns.PostBus("IF") World.advance(1)
  eq(#a.ns.Buses(), 1) eq(a.ns.Buses()[1].bus.free, 4) click(a, "Seat") World.advance(1) eq(a.ns.order.state, "CONFIRMED") eq(b.ns.Buses()[1].bus.free, 3) b.ns.TakeSeat(m.full) World.advance(1)
  m.fire("CHAT_MSG_CHANNEL", "LF port to IF", c.full) World.advance(.5) m.ns.TakeRequest(m.ns.requests[1]) ok(m.chat[1]:find("My portal to Ironforge leaves in 2:5", 1, true), m.chat[1])
  eq(m.step(), "INVITE") m.press() World.advance(1) m.press() World.advance(1) m.press() World.advance(1) eq(#m.party, 4)
  eq(m.step(), "TRADE") doTrade(m, b, 2500) doTrade(m, c, 2500) eq(m.step(), "WAITBUS") World.advance(6) ok(a.ns.OrderStatus(a.ns.order):find("Seat reserved, leaves in", 1, true)) ok(a.ns.OrderStatus(a.ns.order):find("Go to Dun Morogh (50, 30)", 1, true))
  a.x = .5 World.advance(2) doTrade(m, a, 2500) eq(m.step(), "WAITBUS") World.advance(200) eq(m.step(), "PORTAL") eq(m.ns.db.busMinutes, 3)
  m.press() World.advance(1) eq(#b.ns.Buses(), 0) eq(m.step(), "WAITPORTAL") a.map, b.map = 4, 4 World.advance(2) eq(m.step(), "WAITPORTAL", "one still here") c.map = 4 World.advance(2) eq(m.step(), "FINISH") m.press() World.advance(1)
  eq(a.ns.order, nil) eq(b.ns.order, nil) eq(m.ns.db.stats.orders, 3) eq(m.ns.db.stats.copper, 7500) eq(m.items[17032], 2, "one rune") eq(#m.party, 0) eq(m.ns.job, nil)
end)

test("bus: full and paid leaves early, fifth customer is refused", function()
  local m = mage({ map = 3 }) local rs = {} for i = 1, 5 do rs[i] = rider({ first = "R" .. string.char(96 + i), last = "Q" }) end start(m, unpack(rs)) m.x, m.y = .5, .3 duty(m) for _, r in ipairs(rs) do open(r) end m.ns.PostBus("SW") World.advance(1)
  local late = rs[5].ns.Buses()[1] for i = 1, 4 do rs[i].ns.TakeSeat(m.full) World.advance(1) end eq(#rs[5].ns.Buses(), 0, "full bus is gone from the list")
  rs[5].ns.mages["merla frost"].bus = late.bus rs[5].ns.TakeSeat(m.full) World.advance(1) eq(rs[5].ns.order, nil) ok(rs[5].said("has no seat left")) ok(not rs[5].said("took your order"), "never promised a seat")
  for _ = 1, 4 do m.press() World.advance(1) end eq(#m.party, 5) eq(m.step(), "PORTAL", "no need to wait")
end)

test("bus: nobody comes; leave now; passenger cancels; passenger leaves the group", function()
  local m, a, b = mage({ map = 3 }), rider(), rider({ first = "Two", last = "Nd" }) start(m, a, b) m.x, m.y = .5, .3 duty(m) open(a) open(b) m.ns.PostBus("SW") World.advance(181) eq(m.step(), "FINISH") eq(m.g.DoorMageStepButton.text, "Close the bus") m.press() eq(m.ns.job, nil)
  m.ns.PostBus("SW") World.advance(1) a.ns.TakeSeat(m.full) b.ns.TakeSeat(m.full) World.advance(1) eq(#m.ns.job.drops, 2) a.ns.CancelOrder() World.advance(1) eq(#m.ns.job.drops, 1) eq(b.ns.Buses()[1].bus.free, 3)
  m.press() World.advance(1) eq(m.step(), "WAITBUS") b.g.C_PartyInfo.LeaveParty() World.advance(8) eq(#m.ns.job.drops, 0) eq(b.ns.order, nil) ok(b.said("left without you"))
  World.advance(5) a.ns.TakeSeat(m.full) World.advance(1) m.press() World.advance(1) eq(m.step(), "WAITBUS") m.ns.SkipStep() World.advance(1) eq(m.step(), "PORTAL", "Go = leave now")
end)

test("bus: customer in a group is told to leave it; dropped bus tells everyone", function()
  local m, a, b = mage({ map = 3 }), rider(), rider({ first = "Two", last = "Nd" }) start(m, a, b) m.x, m.y = .5, .3 duty(m) open(a) m.ns.PostBus("SW") World.advance(1) MakeParty(b, a) a.ns.TakeSeat(m.full) eq(a.ns.order, nil) ok(a.said("Leave your group first"))
  a.g.C_PartyInfo.LeaveParty() a.ns.TakeSeat(m.full) World.advance(1) m.ns.DropJob() World.advance(1) eq(a.ns.order, nil) eq(#a.ns.Buses(), 0)
end)

test("alert: window closed, survives a relog, fires once, orders in one click", function()
  local m, r = mage(), rider() start(m, r) open(r) basket(r, "IF", 0, 0) click(r, "Alert me") open(r) World.advance(40) eq(#World.channel, 1, "stays in the channel") r.reload(700) World.advance(12) ok(r.ns.IsWatching())
  duty(m, 300) World.advance(2) ok(toast(r).title.text:find("Merla Frost is on duty", 1, true)) ok(not r.ns.IsWatching()) ok((r.sounds or 0) >= 1) toast(r).action.scripts.OnClick() World.advance(1) eq(#m.ns.requests, 1) eq(m.ns.requests[1].city, "IF")
end)

test("alert ignores mages who can't do it", function()
  local m, r = mage({ items = { [17032] = 0 } }), rider() start(m, r) open(r) basket(r, "IF", 0, 0) r.ns.ToggleWatch() duty(m) World.advance(2) ok(r.ns.IsWatching()) m.items[17032] = 2 m.fire("BAG_UPDATE_DELAYED") World.advance(16) ok(not r.ns.IsWatching(), "bought runes, now it fires")
end)

test("favourites first, disliked last and never asked", function()
  local a, b, c, r = mage({ first = "Aa", last = "Mage" }), mage({ first = "Bb", last = "Mage" }), mage({ first = "Cc", last = "Mage" }), rider() start(a, b, c, r) duty(a) duty(b) duty(c) open(r) basket(r, "SW", 0, 0)
  eq(r.ns.SortedMages()[1].mage.name, "Aa Mage") r.ns.ToggleFavourite("Cc Mage") eq(r.ns.SortedMages()[1].mage.name, "Cc Mage") r.ns.lastDone = { mage = "Aa Mage", at = World.now } r.ns.Vote(false) eq(r.ns.SortedMages()[3].mage.name, "Aa Mage")
  r.ns.PlaceOrder(nil) World.advance(1) eq(#a.ns.requests, 0) eq(#b.ns.requests, 1) r.ns.CancelOrder() r.ns.ToggleFavourite("Cc Mage") eq(r.ns.SortedMages()[1].mage.name, "Bb Mage") r.reload() eq(r.ns.db.votes["aa mage"].bad, 1, "votes are saved")
end)

test("vote buttons show after a delivery", function()
  local m, r = mage({ map = 3 }), rider() start(m, r) m.x, m.y = .5, .3 duty(m) open(r) r.ns.SetBasket({ buff = true }) order(r, m) untilStep(m, "FINISH") m.press() World.advance(1) ok(r.ns.lastDone) click(r, "Good") eq(r.ns.db.votes["merla frost"].good, 1) eq(r.ns.lastDone, nil)
end)

test("my usual: same mage, else everyone, also after a relog", function()
  local a, b, r = mage({ first = "Aa", last = "Mage" }), mage({ first = "Bb", last = "Mage" }), rider() start(a, b, r) duty(a) duty(b) open(r) r.ns.OrderUsual() ok(r.said("Order once")) r.ns.SetBasket({ city = "SW", water = 1, buff = true }) r.ns.PlaceOrder("Bb Mage") World.advance(1) r.ns.CancelOrder() r.ns.SetBasket({})
  r.reload(700) World.advance(12) open(r) World.advance(2) click(r, "My usual") World.advance(1) eq(#a.ns.requests, 0) eq(#b.ns.requests, 1) eq(b.ns.requests[1].water, 1) ok(b.ns.requests[1].buff) r.ns.CancelOrder() World.advance(6) b.ns.SetDuty(false) World.advance(1) r.ns.OrderUsual() World.advance(1) eq(#a.ns.requests, 1)
end)

test("auto-pause: AFK, instance, long fights; short fights don't count", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 0, 0) m.afk = true World.advance(3) ok(r.ns.mages["merla frost"].paused) r.ns.PlaceOrder(m.full) eq(r.ns.order, nil) ok(r.said("is away right now")) m.fire("CHAT_MSG_WHISPER", "port sw", r.full) eq(#m.ns.requests, 0)
  m.afk = false World.advance(17) ok(not r.ns.mages["merla frost"].paused) r.ns.PlaceOrder(m.full) World.advance(1) eq(#m.ns.requests, 1) m.combat = true m.fire("PLAYER_REGEN_DISABLED") World.advance(15) eq(m.ns.paused, nil) World.advance(8) eq(m.ns.paused, "in combat") m.combat = false m.fire("PLAYER_REGEN_ENABLED") World.advance(2) eq(m.ns.paused, nil) m.instance = true World.advance(2) eq(m.ns.paused, "in an instance")
  r.ns.CancelOrder() World.advance(6) r.ns.mages["merla frost"].paused = false r.ns.PlaceOrder(m.full) World.advance(1) eq(r.ns.order, nil, "refused by the mage's side too")
end)

test("low stock warning once per rune used", function()
  local m = mage({ items = { [17032] = 4, [17031] = 0, [213548] = 0 } }) start(m) duty(m) ok(not m.said("Low stock")) m.items[17032] = 2 m.fire("BAG_UPDATE_DELAYED") ok(m.said("Low stock: 2")) local n = #m.prints m.fire("BAG_UPDATE_DELAYED") eq(#m.prints, n)
end)

test("reload: customer keeps the order in every phase", function()
  local m, r = mage({ map = 3 }), rider() start(m, r) m.x, m.y = .5, .3 duty(m, 500) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder(m.full) World.advance(1) r.reload() eq(r.ns.order.state, "OPEN") World.advance(12) m.ns.TakeRequest(m.ns.requests[1]) World.advance(1) eq(r.ns.order.state, "CONFIRMED")
  r.reload() World.advance(1) eq(r.ns.order.mage, m.full) m.press() World.advance(1) r.reload() World.advance(1) eq(m.step(), "TRADE") doTrade(m, r, 500) r.reload() untilStep(m, "WAITPORTAL") World.advance(1) eq(r.ns.order.step, "WAITPORTAL")
end)

test("reload: mage keeps duty, job, queue and requests; timers still fit", function()
  local m, a, b, c = mage({ map = 3 }), rider(), rider({ first = "Two", last = "Nd" }), rider({ first = "Thr", last = "Ee" }) start(m, a, b, c) m.x, m.y = .5, .3 duty(m) for _, r in ipairs({ a, b, c }) do open(r) basket(r, "SW", 0, 0) end order(a, m) order(b, m) c.ns.PlaceOrder(m.full) World.advance(1) m.press() World.advance(1)
  m.reload() World.advance(12) ok(m.ns.onDuty) eq(m.ns.job.who, a.full) eq(#m.ns.queue, 1) eq(#m.ns.requests, 1) ok(m.g.DoorMageBar.shown) untilStep(m, "WAITPORTAL") m.reload() World.advance(1) eq(m.step(), "WAITPORTAL") World.advance(60) eq(m.step(), "FINISH") m.press() World.advance(1) eq(m.ns.job.who, b.full) eq(a.ns.order, nil)
end)

test("reload: cancel that arrived while the mage was loading is caught up", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 0, 0) order(r, m) m.logout() r.ns.CancelOrder() World.advance(5) m.load(FILES) World.advance(3) eq(m.ns.job, nil, "customer answered: gone")
end)

test("reload: bus keeps passengers; names load late", function()
  local m, a = mage({ map = 3 }), rider() start(m, a) m.x, m.y = .5, .3 duty(m) open(a) m.ns.PostBus("SW") World.advance(1) a.ns.TakeSeat(m.full) World.advance(1) m.press() World.advance(1) local left = m.ns.job.departs - World.now local first = a.first m.logout() a.first = "Unknown" World.advance(4) m.load(FILES) World.advance(2) a.first = first World.advance(8)
  eq(#m.ns.job.drops, 1) ok(math.abs((m.ns.job.departs - World.now) - (left - 14)) <= 1.5) ok(a.ns.order) World.advance(12) open(a) open(a) World.advance(3) eq(#a.ns.Buses(), 1)
end)

test("relog after ten minutes starts clean and frees the mage", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) basket(r, "SW", 0, 0) order(r, m) r.reload(700) World.advance(12) eq(r.ns.order, nil) m.ns.job.drops[1].told = nil World.advance(2) eq(m.ns.job, nil)
end)

test("clock restart between logout and login keeps timers right", function()
  local m = mage({ map = 3 }) start(m) duty(m) m.ns.PostBus("SW") World.advance(30) m.logout() m.saved.sessions[m.full].clock = m.saved.sessions[m.full].clock + 5000 m.saved.sessions[m.full].job.departs = m.saved.sessions[m.full].job.departs + 5000 m.load(FILES) World.advance(1) ok(math.abs(m.ns.job.departs - World.now - 149) <= 1.5, tostring(m.ns.job.departs - World.now))
end)

test("Trade advert: right channel, length, cooldown, only on duty", function()
  local m = mage() start(m) m.ns.Advertise() eq(#m.chat, 0) duty(m, 999999, 999999, 999999) m.ns.db.fees.buff = 999999 m.spells[11419] = true m.ns.Advertise() eq(#m.chat, 1) ok(m.chat[1]:find("^3: %[DoorMage%] Mage on duty: portals to Stormwind, Ironforge, Darnassus 99g 99s 99c"), m.chat[1]) ok(#m.ns.AdvertText() <= 255, #m.ns.AdvertText()) m.ns.Advertise() eq(#m.chat, 1) ok(m.said("seconds before the next advert"))
  World.advance(61) m.channels = { 1, "General - Dun Morogh", false, 2, "Trade - City", true } m.ns.Advertise() eq(#m.chat, 1) ok(m.said("cities only")) m.channels = { 4, "Handel - Stadt", false } m.ns.Advertise() eq(#m.chat, 2)
end)

test("toasts: Take from a request, Take from an offer, stale request", function()
  local m, r = mage(), rider() start(m, r) duty(m, 100) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder(nil) World.advance(1) open(r) toast(m).action.scripts.OnClick() World.advance(1) ok(toast(r).text.text:find("Offers it for 1s, free now", 1, true), toast(r).text.text) toast(r).action.scripts.OnClick() World.advance(1) eq(m.ns.job.who, r.full)
  m.ns.DropJob() World.advance(6) r.ns.PlaceOrder(m.full) World.advance(1) local press = m.ns.toast.action.scripts.OnClick r.ns.CancelOrder() World.advance(1) press() ok(m.said("That request is gone")) World.advance(30) ok(not m.ns.toast.frame.shown, "goes away by itself")
end)

test("no pop-up for news the open window already shows; outdated offers close", function()
  local a, b, r = mage({ first = "Aa", last = "Mage" }), mage({ first = "Bb", last = "Mage" }), rider() start(a, b, r) duty(a) duty(b) open(a) open(r) basket(r, "SW", 0, 0) r.ns.PlaceOrder(nil) World.advance(1)
  ok(not a.ns.toast.frame.shown, "Work page is open") ok(b.ns.toast.frame.shown) ok((a.sounds or 0) >= 1, "the sound still plays") open(r) a.ns.TakeRequest(a.ns.requests[1]) World.advance(1) b.ns.TakeRequest(b.ns.requests[1]) World.advance(1)
  ok(r.ns.toast.frame.shown) eq(r.ns.toast.title.text, "Bb Mage") r.ns.ConfirmOffer("Aa Mage") ok(not r.ns.toast.frame.shown, "Bb's offer is gone")
end)

test("window: follows its content, remembers its place, scales, resets", function()
  local m, r = mage(), rider() start(m, r) duty(m) open(r) local w = r.g.DoorMageWindow eq(w.h, 634) basket(r, "SW", 0, 0) order(r, m) World.advance(1) ok(w.h < 420, "small while following: " .. w.h) r.ns.CancelOrder() World.advance(1) eq(w.h, 634)
  w.scripts.OnDragStop(w) eq(r.ns.db.winPoint[1], 300) r.reload() open(r) eq(r.g.DoorMageWindow.points[1][1], "TOPLEFT") eq(r.g.DoorMageWindow.points[1][4], 300)
  r.ns.ShowPage("Settings") World.advance(1) click(r, "Reset positions") eq(r.ns.db.winPoint, nil) eq(r.g.DoorMageWindow.points[1][1], "TOP") for _ = 1, 20 do r.ns.SetScale(r.ns.db.scale + .05) end ok(math.abs(r.ns.db.scale - 1.4) < .001) eq(r.g.DoorMageWindow.scale, r.ns.db.scale)
end)

test("list: scrolls with the wheel and stops at the ends", function()
  local r = rider() start(r) local ms = {} for i = 1, 9 do ms[i] = mage({ first = "M" .. string.char(96 + i), last = "Q" }) ms[i].load(FILES) end World.advance(12) for _, m in ipairs(ms) do duty(m) end open(r) World.advance(3)
  local list for _, w in ipairs(r.widgets) do if w.scripts.OnMouseWheel and w:IsVisible() then list = w end end eq(#list.items, 9) eq(list.rows[1].top.text:sub(1, 4), "Ma Q") ok(list.thumb.shown) list.scripts.OnMouseWheel(list, 1) eq(list.at, 0) for _ = 1, 12 do list.scripts.OnMouseWheel(list, -1) end eq(list.at, 5) eq(list.rows[4].top.text:sub(1, 4), "Mi Q")
  for i = 1, 6 do ms[i].ns.SetDuty(false) end World.advance(1) eq(#list.items, 3) eq(list.at, 0, "jumps back when the list shrinks") ok(not list.thumb.shown) ok(not list.rows[4].shown)
end)

test("minimap button: click, right click, drag, switch off", function()
  local m = mage() start(m) local b = m.g.DoorMageMinimapButton ok(b.shown) b.scripts.OnClick(b, "LeftButton") ok(m.g.DoorMageWindow.shown) b.scripts.OnClick(b, "RightButton") ok(m.ns.onDuty) b.scripts.OnDragStart(b) World.advance(.1) b.scripts.OnDragStop(b) ok(math.abs(m.ns.db.minimapAngle - 45) < .01, m.ns.db.minimapAngle)
  m.ns.ShowPage("Settings") World.advance(1) m.ns.db.minimap = false m.ns.ShowMinimapButton(false) ok(not b.shown) m.reload() World.advance(1) eq(m.g.DoorMageMinimapButton, nil)
end)

test("prices: silver in, capped, shown as gold", function()
  local m = mage() start(m) open(m) m.ns.ShowPage("Settings") World.advance(1) local box for _, w in ipairs(m.widgets) do if w.kind == "EditBox" then box = box or w end end box:SetNumber(150) box.scripts.OnEditFocusLost(box) eq(m.ns.db.fees.portal, 15000) box:SetNumber(99999) box.scripts.OnEditFocusLost(box) eq(m.ns.db.fees.portal, 1000000) eq(box.num, 10000)
end)

test("every texture and font the code asks for exists; no other client language breaks", function()
  local r = rider({ faction = "Horde" }) start(r) open(r) local k = NewClient({ first = "Ko", last = "Kr", class = "MAGE", level = 60, locale = "koKR" }) k.load(FILES) World.advance(12) k.g.SlashCmdList.DOORMAGE("") for _, p in ipairs({ "Order", "Work", "Settings" }) do k.ns.ShowPage(p) World.advance(.5) end
  for f in pairs(FILES_USED) do ok(HAVE_FILE(f), "missing " .. f) end
end)

test("secret values never break or leak", function()
  local m, r = mage({ map = 3 }), rider() local SECRET = setmetatable({}, { __index = function() error("read a secret") end, __concat = function() error("read a secret") end }) start(m, r) rawset(m.g, "issecretvalue", function(v) return v == SECRET end) duty(m)
  m.fire("CHAT_MSG_CHANNEL", SECRET, r.full) m.fire("CHAT_MSG_WHISPER", "port sw", SECRET) m.fire("CHAT_MSG_SYSTEM", SECRET) m.fire("CHAT_MSG_ADDON", "DoorMage", SECRET, "WHISPER", r.full) m.fire("CHAT_MSG_CHANNEL_JOIN", "", SECRET, "", SECRET, "", "", 0, 5, SECRET) m.fire("UNIT_SPELLCAST_SUCCEEDED", SECRET, "", SECRET) m.fire("UI_INFO_MESSAGE", 1, SECRET) World.advance(2) eq(#m.ns.requests, 0)
end)

test("upgrade from 0.1 saved settings", function()
  local m = mage() m.saved = { fees = { portal = 700, water = 0, food = 0 }, travels = false, readChat = true, blocked = { ["bob x"] = true }, stats = { orders = 3, copper = 9 } } start(m) eq(m.ns.db.fees.portal, 700) eq(m.ns.db.fees.seat, 0) eq(m.ns.db.travels, false) eq(m.ns.db.stats.orders, 3) eq(m.ns.db.stats.avg, 240) ok(m.ns.IsBlocked("Bob X"))
end)

test("horde character never orders an alliance city from the account's memory", function()
  local r = rider({ faction = "Horde" }) start(r) r.ns.SetBasket({ city = "SW", water = 1 }) eq(r.ns.basket.city, nil) r.ns.SetBasket({ city = "UC" }) eq(r.ns.basket.city, "UC")
end)

test("chaos: 3 mages, 6 customers, random clicks; both sides still agree", function()
  CHAOS = 0
  for seed = 1, (SEEDS or 25) do
    reset() math.randomseed(seed) local calm = ({ 0, 60, 85, 95 })[seed % 4 + 1] local ms, rs = {}, {} local function pick(t) return t[math.random(#t)] end
    for i = 1, 3 do ms[i] = mage({ first = "M" .. string.char(96 + i), last = "Frost", map = 3, resting = i == 1, items = { [17032] = 30, [17031] = 30, [213548] = 30 } }) ms[i].x, ms[i].y = .5, .3 end
    for i = 1, 6 do rs[i] = rider({ first = "R" .. string.char(96 + i), last = "Sen", level = math.random(1, 60), resting = i < 3 }) end
    local all = {} for _, c in ipairs(ms) do all[#all + 1] = c end for _, c in ipairs(rs) do all[#all + 1] = c end start(unpack(all))
    for _, m in ipairs(ms) do duty(m, math.random(0, 2) * 500, 100, 0) m.ns.db.fees.seat = math.random(0, 1) * 300 end for _, r in ipairs(rs) do open(r) end
    local trail = {}
    for step = 1, 160 do
      local m, r, dice = pick(ms), pick(rs), math.random(100)
      -- Most of the time people simply get on with it: accept, travel, pay, click the next step.
      if math.random(100) <= calm then
        m = ms[math.random(2)] dice = 0 m.afk = false if m.combat then m.combat = false m.fire("PLAYER_REGEN_ENABLED") end if not m.ns.onDuty then m.ns.SetDuty(true) end
        local job = m.ns.job
        if m.trade and m.trade.other.ns.order and m.step() == "WAITPAY" or m.trade and m.step() == "WAITPAY" then m.trade.other.pay(m.ns.job.state.drop.fee) m.completeTrade()
        elseif m.trade then if m.step() == "FILL" and m.g.DoorMageBar.shown then m.press() else m.completeTrade() end
        elseif job and m.step() == "WAITINVITE" then local c = World.clients[job.who:lower()] if c.party.leader and #c.party < 5 and #m.party == 0 then c.party.leader.g.C_PartyInfo.InviteUnit(m.full) else m.ns.SkipStep() end
        elseif job and (m.step() == "WAITCOME" or m.step() == "TRAVEL" or m.step() == "WAITBUS") then for _, d in ipairs(job.drops) do local c = World.clients[d.name:lower()] c.map, c.x, c.y = m.map, m.x, m.y end if m.step() == "WAITBUS" and math.random(3) == 1 then m.ns.SkipStep() end
        elseif job and m.step() == "WAITPORTAL" then for _, d in ipairs(job.drops) do World.clients[d.name:lower()].map = 2 end
        elseif job and m.g.DoorMageBar.shown and m.g.DoorMageStepButton.enabled then
          local c = m.step() == "SCROLL" and World.clients[job.state.drop.name:lower()] if c then c.resting = true end
          if (m.step() == "INVITE" or m.step() == "LOST") and #World.clients[job.state.drop.name:lower()].party > 0 then World.clients[job.state.drop.name:lower()].g.C_PartyInfo.LeaveParty() end m.press()
        elseif m.ns.requests[1] then m.ns.TakeRequest(m.ns.requests[1])
        elseif not r.ns.order then dice = math.random(17) end
      end
      trail[#trail + 1] = dice CHAOS = CHAOS + 1
      if dice == 0 then elseif dice <= 14 then r.ns.SetBasket({ city = math.random(3) == 1 and pick({ "SW", "IF" }) or nil, water = math.random(0, 2), food = math.random(0, 2), buff = math.random(3) == 1, party = math.random(3) == 1 }) if math.random(3) == 1 then r.ns.PlaceOrder(nil) else r.ns.PlaceOrder(m.full) end
      elseif dice <= 17 then r.ns.TakeSeat(m.full)
      elseif dice <= 21 then r.ns.CancelOrder()
      elseif dice <= 24 then r.ns.OrderUsual()
      elseif dice <= 34 then local q = m.ns.requests[1] if q then m.ns.TakeRequest(q) end
      elseif dice <= 62 then if m.ns.job and m.g.DoorMageBar.shown and m.g.DoorMageStepButton.enabled and not (m.step() == "SCROLL" and not (m.ns.job.state.unit and (World.clients[m.ns.job.state.drop.name:lower()] or {}).resting)) then m.press() end
      elseif dice <= 66 then m.ns.SkipStep()
      elseif dice <= 67 then m.ns.DropJob()
      elseif dice <= 69 then m.ns.PostBus(pick({ "SW", "IF" }))
      elseif dice <= 76 then if m.trade then if math.random(4) > 1 then m.trade.other.pay(math.random(0, 3) * 300) m.completeTrade() else local o = m.trade.other m.trade, o.trade = nil, nil for _, bag in pairs(m.bags) do for _, it in pairs(bag) do it.locked = nil end end m.fire("TRADE_CLOSED") o.fire("TRADE_CLOSED") end end
      elseif dice <= 80 then if r.ns.order then for _, o in pairs(r.ns.order.offers) do r.ns.ConfirmOffer(o.name) break end end
      elseif dice <= 83 then if r.ns.order and r.ns.order.mage then local _, act = r.ns.OrderAction(r.ns.order) if act then act() end end
      elseif dice <= 85 then local c = pick(all) if not c.trade then c.reload(math.random(1, 8)) World.advance(12) end
      elseif dice <= 88 then local c = pick(all) if #c.party > 1 and not c.trade then c.g.C_PartyInfo.LeaveParty() end
      elseif dice <= 90 then if #r.party == 0 and #rs[1].party == 0 and r ~= rs[1] then MakeParty(rs[1], r) end
      elseif dice <= 92 then m.afk = not m.afk
      elseif dice <= 94 then r.map, r.x, r.y = pick({ 2, 3, 4, 9 }), .5, .3
      elseif dice <= 95 then m.ns.SetDuty(not m.ns.onDuty)
      elseif dice <= 97 then local c = pick(ms) c.combat = not c.combat c.fire(c.combat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
      else m.map, m.x, m.y = 3, .5, .3 end
      World.advance(math.random() * 3)
    end
    for _, c in ipairs(all) do if c.combat then c.combat = false c.fire("PLAYER_REGEN_ENABLED") end end World.advance(8)
    for _, r in ipairs(rs) do local o = r.ns.order if o and o.mage then
      local m, found = World.clients[o.mage:lower()], false for _, job in ipairs({ m.ns.job or { drops = {} }, unpack(m.ns.queue) }) do for _, d in ipairs(job.drops) do if d.id == o.id then found = true end end end
      ok(found, "seed " .. seed .. ": " .. r.full .. " waits for " .. o.mage .. " who has no such job, step " .. tostring(o.step) .. " after " .. table.concat(trail, " ")) end end
    for _, m in ipairs(ms) do for _, job in ipairs({ m.ns.job or { drops = {} }, unpack(m.ns.queue) }) do for _, d in ipairs(job.drops) do if d.source == "addon" then
      local o = World.clients[d.name:lower()].ns.order ok(o and o.id == d.id, "seed " .. seed .. ": " .. m.full .. " delivers to " .. d.name .. " who has no such order, step " .. tostring(job.step) .. " after " .. table.concat(trail, " ")) end end end
      ok(m.ns.db.stats.copper >= 0) CHAOS_DONE = (CHAOS_DONE or 0) + m.ns.db.stats.orders end
    for _, r in ipairs(rs) do CHAOS_BUFFS = (CHAOS_BUFFS or 0) + #r.buffs end
  end
end)

test("mage's side refuses what it can't do, even if the customer's list was old", function()
  local m, r = mage({ items = { [17032] = 1 } }), rider() start(m, r) duty(m) open(r) m.items[17032] = 0 basket(r, "SW", 0, 0) r.ns.PlaceOrder(m.full) World.advance(1) eq(#m.ns.requests, 0) ok(r.said("cannot do this order"))
  m.items[17032] = 1 m.fire("CHAT_MSG_ADDON", "DoorMage", "2;O;5;SW;0;0;0;20m;1;1;2;0;0", "WHISPER", r.full) eq(#m.ns.requests, 0, "portal for a full group")
end)

test("skipping the travel step without a group still asks for a target", function()
  local m = mage({ map = 3 }) local g = { rider() } for i, n in ipairs({ "Aa", "Bb", "Cc", "Dd" }) do g[i + 1] = rider({ first = n, last = "Full" }) end start(m, unpack(g)) duty(m) MakeParty(unpack(g)) open(g[1]) g[1].ns.SetBasket({ water = 1 }) order(g[1], m) untilStep(m, "TRAVEL") m.ns.SkipStep() World.advance(1) eq(m.step(), "TARGET")
  m.logout() eq(m.saved.sessions[m.full].job.state, nil, "no leftovers in the saved job")
end)

test("a new toast is not closed by the old one's timer", function()
  local r = rider() start(r) r.ns.Toast("one") World.advance(20) r.ns.Toast("two") World.advance(10) ok(r.ns.toast.frame.shown) World.advance(20) ok(not r.ns.toast.frame.shown)
end)

test("chat parser", function()
  local c = rider() start(c) local P = c.ns.ParseRequest
  local function want(line, direct, city, water, food) local x = P(line, direct) local got = x and (tostring(x.city) .. x.water .. x.food) or "none"
    eq(got, city == false and "none" or tostring(city) .. (water or 0) .. (food or 0), line) end
  want("LF port to IF pls", false, "IF") want("lf portal sw", false, "SW") want("anyone port darnassus?", false, "DAR") want("need port from IF to SW", false, "SW")
  want("in ironforge, need a port to stormwind", false, "SW") want("WTB portal to Thunder Bluff", false, "TB") want("any mage for water?", false, nil, 1) want("WTB 2 stacks of water and food", false, nil, 2, 1)
  want("40 water please", true, nil, 2) want("port org", true, "ORG") want("water", true, nil, 1) want("LF port to UC + 2 stacks water", false, "UC", 2)
  want("WTS ports to SW and IF, tips welcome", false, false) want("mage here selling portals SW", false, false) want("WTS ports, anyone need SW?", false, false) want("need food for cooking", false, false) want("if anyone needs help let me know", false, false)
  want("LF tank for deadmines", false, false) want("what if I need a port", false, false) want("LFM strat need healer", false, false) want("is the port in menethil bugged?", false, false) want("hello", true, false)
  ok(P("can i get int buff pls", true).buff) ok(P("LF mage for arcane intellect and port to SW", false).buff) eq(P("LF mage for arcane intellect and port to SW", false).city, "SW")
end)
return results

-- Data.lua: spell, item and city tables. Change IDs here only.
local _, ns = ...

ns.VERSION = "0.3.0"
ns.PREFIX = "DoorMage"      -- addon message prefix (max 16 characters)
ns.CHANNEL = "DoorMageNet"  -- used only to see who is around, never to send
ns.PROTOCOL = "2"           -- raise this when message fields change

ns.STACK = 20
ns.MAX_STACKS = 6           -- a trade holds six items
ns.MAX_FEE = 100 * 10000    -- 100g sanity limit, in copper

ns.ITEM_SCROLL = 213548     -- Scroll of Liminal Passage
ns.ITEM_RUNE_PORTAL = 17032
ns.ITEM_RUNE_TELEPORT = 17031

ns.CITIES = {
  SW  = { name = "Stormwind",     portal = 10059, teleport = 3561 },
  IF  = { name = "Ironforge",     portal = 11416, teleport = 3562 },
  DAR = { name = "Darnassus",     portal = 11419, teleport = 3565 },
  ORG = { name = "Orgrimmar",     portal = 11417, teleport = 3567 },
  UC  = { name = "Undercity",     portal = 11418, teleport = 3563 },
  TB  = { name = "Thunder Bluff", portal = 11420, teleport = 3566 },
}
ns.CITY_ORDER = {
  Alliance = { "SW", "IF", "DAR" },
  Horde    = { "ORG", "UC", "TB" },
}

-- Lowest rank first. level = level needed to eat or drink it.
ns.GOODS = {
  water = {
    { item = 5350, level = 1,  spell = 5504 },
    { item = 2288, level = 5,  spell = 5505 },
    { item = 2136, level = 15, spell = 5506 },
    { item = 3772, level = 25, spell = 6127 },
    { item = 8077, level = 35, spell = 10138 },
    { item = 8078, level = 45, spell = 10139 },
    { item = 8079, level = 55, spell = 10140 },
  },
  food = {
    { item = 5349,  level = 1,  spell = 587 },
    { item = 1113,  level = 5,  spell = 597 },
    { item = 1114,  level = 15, spell = 990 },
    { item = 1487,  level = 25, spell = 6129 },
    { item = 8075,  level = 35, spell = 10144 },
    { item = 8076,  level = 45, spell = 10145 },
    { item = 22895, level = 55, spell = 28612 },
  },
}

-- Arcane Intellect. A target can take a rank up to 10 levels above its own level.
ns.BUFFS = {
  { level = 1,  spell = 1459 },
  { level = 14, spell = 1460 },
  { level = 28, spell = 1461 },
  { level = 42, spell = 10156 },
  { level = 56, spell = 10157 },
}
ns.BUFF_REACH = 10

ns.MAX_CREW = 5             -- one party order covers a full party
ns.MAX_QUEUE = 5            -- accepted orders waiting behind the current one
ns.BUS_SEATS = 4            -- a party has room for four passengers
ns.BUS_MINUTES = { 2, 3, 5, 10 }
ns.LOW_RUNES = 3            -- warn below this many Runes of Portals

-- Name of the Trade channel per client language.
ns.TRADE_NAMES = { "trade", "handel", "commerce", "comercio", "commercio", "comércio" }

ns.DEFAULTS = {
  fees = { portal = 0, water = 0, food = 0, buff = 0, seat = 0 }, -- copper; 0 means tips
  travels = true,        -- mage comes to the customer
  readChat = true,       -- also pick up requests typed in chat
  sound = true,          -- alert sound
  busMinutes = 3,
  scale = 1,             -- window size
  minimap = true,
  minimapAngle = 215,    -- degrees around the minimap
  blocked = {},
  favs = {},             -- [lowercase name] = true
  votes = {},            -- [lowercase name] = { good = n, bad = n }, private
  usual = {},            -- [character] = last basket and mage
  watch = {},            -- [character] = basket to be told about
  sessions = {},         -- [character] = live order and deliveries, for /reload
  stats = { orders = 0, copper = 0, avg = 240 },
}

-- Parser.lua: turns a typed line ("lf port to IF pls") into a request.
-- Pure text in, table out, so it is easy to test and extend.
local _, ns = ...

local ALIASES = {
  { "stormwind", "SW" }, { "storm wind", "SW" }, { "sw", "SW" },
  { "ironforge", "IF" }, { "iron forge", "IF" }, { "if", "IF" },
  { "darnassus", "DAR" }, { "darnasus", "DAR" }, { "darna", "DAR" }, { "darn", "DAR" },
  { "orgrimmar", "ORG" }, { "orgrimar", "ORG" }, { "orgri", "ORG" }, { "org", "ORG" }, { "og", "ORG" },
  { "undercity", "UC" }, { "under city", "UC" }, { "uc", "UC" },
  { "thunder bluff", "TB" }, { "thunderbluff", "TB" }, { "tb", "TB" },
}
local PORT_WORDS = { "port", "ports", "portal", "portals", "porter" }
local BUY_WORDS = { "lf", "wtb", "need", "needs", "looking for", "anyone", "any mage", "any mages",
  "can someone", "can i get", "could i get", "can you", "could you", "please", "pls", "plz", "want" }
local SELL_WORDS = { "wts", "selling", "sell", "offering", "mage here", "available", "cheap ports", "your tips" }

local function Has(text, words)
  for _, word in ipairs(words) do
    if text:find(" " .. word .. " ", 1, true) then return true end
  end
  return false
end

local function FindCity(text)
  -- "to X" and "port X" say where someone wants to go.
  for _, lead in ipairs({ "to", "port", "portal" }) do
    for _, alias in ipairs(ALIASES) do
      if text:find(" " .. lead .. " " .. alias[1] .. " ", 1, true) then return alias[2] end
    end
  end
  -- Otherwise any city that is not where they are now. "if" alone is an English word.
  local rest = text
  for _, lead in ipairs({ "from", "in", "at", "near" }) do
    for _, alias in ipairs(ALIASES) do
      rest = rest:gsub(" " .. lead .. " " .. alias[1] .. " ", "  ")
    end
  end
  for _, alias in ipairs(ALIASES) do
    local word = " " .. alias[1] .. " "
    if alias[1] == "if" then word = " if port" end
    if rest:find(word, 1, true) then return alias[2] end
  end
end

local function Stacks(text, words)
  for _, word in ipairs(words) do
    if text:find(" " .. word .. " ", 1, true) then
      local n = tonumber(text:match(" (%d+) stacks? of " .. word .. " ") or text:match(" (%d+) stacks? " .. word .. " "))
      if n then return math.max(1, math.min(ns.MAX_STACKS, n)) end
      n = tonumber(text:match(" (%d+) " .. word .. " "))
      if n and n >= ns.STACK then return math.min(ns.MAX_STACKS, math.ceil(n / ns.STACK)) end
      if n and n > 0 then return math.min(ns.MAX_STACKS, n) end
      return 1
    end
  end
  return 0
end

-- direct = true for whispers, where the person already chose to talk to you.
function ns.ParseRequest(line, direct)
  if type(line) ~= "string" or #line > 255 then return nil end
  local question = line:find("?", 1, true) ~= nil
  local text = " " .. line:lower():gsub("[%p%c]", " "):gsub("%s+", " ") .. " "
  text = text:gsub("%s+", " ")
  local buying = question or Has(text, BUY_WORDS)
  if Has(text, SELL_WORDS) then return nil end
  if not direct and not buying then return nil end

  local out = { city = nil, water = 0, food = 0, buff = nil }
  if Has(text, PORT_WORDS) then out.city = FindCity(text) end

  local water = Stacks(text, { "water", "waters" })
  local food = Stacks(text, { "food", "bread" })
  -- "Need food" in public chat is often cooking. Ask for a clear mage hint.
  local clear = direct or out.city or (water > 0 and food > 0)
    or Has(text, { "mage", "mages", "conjured", "conjure", "stack", "stacks" })
  if clear then
    out.water = water
    out.food = math.min(food, ns.MAX_STACKS - water)
  end
  if Has(text, { "arcane intellect", "int buff", "intellect buff", "intellect" }) then out.buff = true end
  if ns.BasketEmpty(out) then return nil end
  return out
end

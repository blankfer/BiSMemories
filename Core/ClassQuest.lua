--[[
  BiSMemories :: Core/ClassQuest.lua - CLASS QUESTS (11 Dec 2026).

  Arn: "i just did a shaman class quest in scholomace and it felt pretty epic but missed out on a screenshot memorie".
  The camera listened to no quest event at all, and Death Knight Darkreaver - a summoned rare, not a dungeon-journal
  boss - sends no ENCOUNTER_END, so the boss trigger never fired either. The research: reports/Forever class quest
  memories.md (in C:\Users\arnol\BiS).

  TWO PICTURES PER CLASS QUEST THAT HAS WORK IN IT:
    THE MOMENT   - the quest turns complete in your log: Darkreaver falls, the demon is bound, the last relic is picked
                   up. Asked on QUEST_LOG_UPDATE; the quest log reads plainly inside a dungeon, in a fight too (measured
                   21 Nov, solved.md). Never by a creature's name or yell: inside, those come secret.
    THE TURN-IN  - QUEST_TURNED_IN, at the quest giver, with the reward.
  A quest with no objectives (a letter to your trainer) is complete the moment you take it: no moment, no picture.
  A known epic one (CQ.KNOWN) gets its turn-in picture even when the moment was missed.

  WHAT MAKES IT A CLASS QUEST, first answer wins (CQ.IsClass):
    "tag"    - the client's own quest tag 21, "Class" (C_QuestLog.GetQuestTagInfo; UNVERIFIED that Forever sets it)
    "header" - the quest log files it under your class's name (Classic puts class quests under "Shaman")
    "known"  - CQ.KNOWN, the big ones out of the research (fan-guide ids, mostly UNVERIFIED - the game's own answer
               above comes first)

  LEAN. QUEST_LOG_UPDATE fires at every kill. With no class quest carried it costs one table look and nothing asked of
  the client; with one carried, one IsComplete each. The log is walked only on QUEST_ACCEPTED, QUEST_REMOVED and
  PLAYER_ENTERING_WORLD. The events are registered once at load, with the rest (Memories.lua M.Start - never switched
  from a timer: a gamepad refuses that).

  THE BOOK: what you carry is kept per character (`M.Char().classq` = { [questID] = { title, done, shot, goneAt } }),
  so a quest taken today and handed in tomorrow still gets its turn-in picture.

  ATTUNEMENTS AND DUNGEON KEYS (11 Dec 2026, Arn picked it from the "what else" list): the same two pictures for the
  quests that open a raid or a dungeon (CQ.ATTUNE) - the Drakefire Amulet, Attunement to the Core, the Seal of
  Ascension... Their own switch and word, `attune` / "Attunement"; they ride this file's book and events (how = "attune"),
  so nothing new is asked of the client. Barrow Deeps and Hyjal open by reputation (Honored, The Watchers), not a quest.
]]
local ADDON, ns = ...
local M = ns.M

local CQ = {}
ns.CQ = CQ

-- ON for everyone, new and existing (a setting added after 1.0 is WRITTEN in, never read off nil - Init.lua ns.ADDED)
ns.ADDED[#ns.ADDED + 1] = { stamp = "classq1", values = { classquest = true } }

CQ.TAG_CLASS = 21                   -- Enum.QuestTag.Class
CQ.GONE_KEEP = 5 * 60               -- a finished quest no longer in the log is forgotten this long after (turned in or dropped)

-- THE BIG ONES (the research, 11 Dec 2026; ids from fan guides and Classic data, UNVERIFIED unless said)
CQ.KNOWN = {
  [7668] = true, [8258] = true, [97169] = true,                 -- shaman: The Darkreaver Menace (Scholomance)
  [7647] = true, [97185] = true,                                -- paladin chargers: Judgment and Redemption / Justice and Retribution
  [1661] = true, [94971] = true,                                -- paladin warhorse: Tome of Nobility / A Paladin's Steed
  [4490] = true, [7631] = true,                                 -- warlock: the Felsteed, Dreadsteed of Xoroth
  [7603] = true, [7583] = true,                                 -- warlock: Kroshius (Infernal), the Doomguard ritual
  [80455] = true, [84124] = true,                               -- rogue: Biding Our Time (Zul'Farrak); warrior: Legacy of Valor
  [7622] = true, [7636] = true,                                 -- priest: Benediction's Eris; hunter: Rhok'delar
  [98397] = true, [98362] = true,                               -- druid: Cat Form
  [9364] = true, [1955] = true,                                 -- mage: Polymorph: Pig, The Exorcism
}

-- ATTUNEMENTS AND DUNGEON KEYS: the quest that opens the door. Ids and names out of ForeverDungeonJournal 3.0.7's data
-- (a Forever addon, read only - its Onyxia page names 6502/6602 for the 1.60 client), BETA until one is seen in game.
ns.ADDED[#ns.ADDED + 1] = { stamp = "attune1", values = { attune = true } }
CQ.ATTUNE = {
  [6502] = "Onyxia's Lair", [6602] = "Onyxia's Lair",          -- Drakefire Amulet (A) / Blood of the Black Dragon Champion (H)
  [7848] = "Molten Core",                                       -- Attunement to the Core
  [7761] = "Blackwing Lair",                                    -- Blackhand's Command
  [4742] = "Upper Blackrock Spire", [4743] = "Upper Blackrock Spire", -- Seal of Ascension, both steps
  [5505] = "Scholomance", [5511] = "Scholomance",               -- The Key to Scholomance (A / H)
  [3802] = "Blackrock Depths",                                  -- Dark Iron Legacy: the Shadowforge Key
  [7046] = "Maraudon",                                          -- The Scepter of Celebras
}

--- Which trigger a carried quest shoots under ("attune" or "classquest"), and its fallback name.
function CQ.KindOf(id, how)
  if how == "attune" or CQ.ATTUNE[id] then
    return "attune", CQ.ATTUNE[id] and (CQ.ATTUNE[id] .. " attunement") or "an attunement"
  end
  return "classquest", "a class quest"
end

local function plain(v)
  if v == nil then return nil end
  if issecretvalue then
    local ok, hidden = pcall(issecretvalue, v)
    if not ok or hidden then return nil end
  end
  return v
end
local function now() return (time and time()) or 0 end
local function QL() return rawget(_G, "C_QuestLog") end

--- The book of class quests this character carries.
function CQ.Book()
  local c = M.Char()
  c.classq = type(c.classq) == "table" and c.classq or {}
  return c.classq
end

--- Your class's name as the quest log writes it ("Shaman").
function CQ.ClassName()
  if not UnitClass then return nil end
  local ok, name = pcall(UnitClass, "player")
  name = ok and plain(name) or nil
  return type(name) == "string" and name or nil
end

--- Is this quest one we watch? Answers how we know ("attune", "tag", "header", "known") or nil.
function CQ.IsClass(id, header)
  if CQ.ATTUNE[id] then return "attune" end                   -- a door, before anything is asked of the client
  local q = QL()
  if q and q.GetQuestTagInfo then
    local ok, tag = pcall(q.GetQuestTagInfo, id)
    if ok and type(tag) == "table" then
      if plain(tag.tagID) == CQ.TAG_CLASS then return "tag" end
      local cls = CQ.ClassName()
      if plain(tag.tagName) == "Class" or (cls and plain(tag.tagName) == cls) then return "tag" end
    end
  end
  local cls = CQ.ClassName()
  if cls and header and header == cls then return "header" end
  if CQ.KNOWN[id] then return "known" end
  return nil
end

--- Does the quest have work in it (objectives)? A letter to your trainer has none.
function CQ.HasWork(id)
  local q = QL()
  if not (q and q.GetQuestObjectives) then return true end     -- cannot tell: the moment decides
  local ok, objs = pcall(q.GetQuestObjectives, id)
  if not ok or type(objs) ~= "table" then return true end
  return #objs > 0
end

--- Has the quest turned complete? (plain true only - a hidden or failed answer is "not yet")
function CQ.Done(id)
  local q = QL()
  if not (q and q.IsComplete) then return false end
  local ok, done = pcall(q.IsComplete, id)
  return ok and plain(done) == true
end

--- Walk the quest log once: every class quest carried goes in the book, its state as it is now (so a login or an
--- accept never counts as the moment). A finished one no longer in the log keeps CQ.GONE_KEEP for its turn-in.
--- Answers how many class quests are carried.
function CQ.Walk()
  local q = QL()
  local book = CQ.Book()
  if not (q and q.GetNumQuestLogEntries and q.GetInfo) then return 0 end
  local ok, n = pcall(q.GetNumQuestLogEntries)
  n = ok and tonumber(plain(n)) or 0
  local seen, header, carried = {}, nil, 0
  for i = 1, n do
    local got, info = pcall(q.GetInfo, i)
    if got and type(info) == "table" then
      if plain(info.isHeader) == true then
        header = plain(info.title)
      else
        local id = tonumber(plain(info.questID))
        if id and id > 0 then
          local how = CQ.IsClass(id, header)
          if how then
            seen[id] = true
            carried = carried + 1
            local w = book[id]
            if not w then
              w = { title = plain(info.title), how = how, work = CQ.HasWork(id) }
              w.done = CQ.Done(id)
              book[id] = w
            end
            w.goneAt = nil
          end
        end
      end
    end
  end
  local t = now()
  for id, w in pairs(book) do
    if not seen[id] then
      if not w.done then
        book[id] = nil                                   -- dropped before it was finished
      elseif not w.goneAt then
        w.goneAt = t
      elseif t - w.goneAt > CQ.GONE_KEEP then
        book[id] = nil
      end
    end
  end
  return carried
end

--- QUEST_LOG_UPDATE: has a class quest you carry just turned complete? Then it is THE MOMENT.
function CQ.Check()
  local book = CQ.Book()
  if next(book) == nil then return nil, "no class quest carried" end
  for id, w in pairs(book) do
    if not w.done and not w.goneAt and CQ.Done(id) then
      w.done = true
      if w.work == false then return nil, "a class quest with nothing to do" end
      local kind, name = CQ.KindOf(id, w.how)
      local entry, why = M.Shoot(kind, tostring(w.title or name) .. " - done", nil, { quest = id })
      if entry then w.shot = true end
      return entry, why
    end
  end
  return nil, "no class quest finished"
end

--- QUEST_TURNED_IN: a class quest handed in whose moment was photographed, or a big one (CQ.KNOWN) - the reward.
function CQ.TurnedIn(id)
  id = tonumber(plain(id))
  if not id then return nil, "no quest" end
  local book = CQ.Book()
  local w = book[id]
  book[id] = nil
  local big = CQ.KNOWN[id] or CQ.ATTUNE[id]
  if not w then
    if not big then return nil, "not a class quest we carried" end
    local q = QL()
    local title
    if q and q.GetTitleForQuestID then
      local ok, t = pcall(q.GetTitleForQuestID, id)
      title = ok and plain(t) or nil
    end
    w = { title = title, shot = true }
  end
  if not (w.shot or big) then return nil, "a class quest with nothing to do" end
  local kind, name = CQ.KindOf(id, w.how)
  return M.Shoot(kind, tostring(w.title or name) .. " - turned in", nil, { quest = id })
end

--- M.Decide's quest branch (Memories.lua).
function CQ.OnEvent(event, ...)
  if event == "QUEST_LOG_UPDATE" then return CQ.Check() end
  if event == "QUEST_TURNED_IN" then return CQ.TurnedIn(select(1, ...)) end
  if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
    return nil, ("%d class quests carried"):format(CQ.Walk())
  end
  return nil, "ignored"
end

-- the events, registered once at load with the camera's own (Memories.lua M.Start runs after every file is read)
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN" }) do
  M.EVENTS[#M.EVENTS + 1] = e
end

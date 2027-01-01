--[[
  BiSMemories :: Core/Memories.lua - the camera, and the note of why it fired.

  A screenshot on its own is a file called WoWScrnShot_091826_204431.jpg. A year later nobody knows
  what it was. So every shot this addon takes is written down beside it: what happened, where, at
  what level, who was in the group -- and the filename stem the client will have used, so a picture
  can be matched to its moment without guessing.

  WHY IT WORKS ON WOW FOREVER. Nothing here reads a number the client hides. Forever makes health,
  auras, cooldowns and stats secret while the secure lockdown is on, and never fires the combat log
  (measured 17 Sep 2026, _bisdev/docs/forever-secret-values.md) -- but zone, level, loot lines,
  roster and `Screenshot()` are all plainly readable, in combat and out. That is why this addon was
  Forever-first: it asks the client only for things the client still tells anyone.

  Every event is registered through pcall. A client that has never heard of ACHIEVEMENT_EARNED must
  not take the file down with it -- the two clients this TOC claims are ten expansions apart.
]]
local ADDON, ns = ...

local M = {}
ns.M = M

-- What is worth a photograph. Each is a switch in the DB, and `/bism off boss` turns one off. `word` is
-- the kind in plain words (Arn, 21 Oct review: the journal and the album printed "levelup").
-- `on` is what a NEW install starts with (Forever 1.0, 7 Nov 2026: the big moments only - see ns.WAS below for
-- what an existing player keeps).
local TRIGGERS = {
  { key = "levelup",     label = "levelling up",          on = true, word = "Level up" },
  { key = "boss",        label = "a boss's first kill, or your fastest", on = true, word = "Boss" },
  { key = "loot",        label = "rare loot",             on = false, word = "Loot" },
  { key = "achievement", label = "an achievement",        on = true, word = "Achievement" },
  { key = "death",       label = "a death worth keeping", on = false, word = "Death" },
  { key = "duel",        label = "winning a duel",        on = false, word = "Duel" },
  { key = "zone",        label = "a zone you have never seen", on = false, word = "New place" },
  { key = "exalted",     label = "going exalted",         on = false, word = "Exalted" },
  { key = "candid",      label = "one candid a week",     on = false, word = "Candid" },
  { key = "first",       label = "firsts: a mount, riding", on = true, word = "First" },
  { key = "gamba",       label = "your biggest gamba win", on = false, word = "Gamba" },
  { key = "group",       label = "group photos",          on = false, word = "Group photo" },
  -- 11 Dec 2026 (Core/ClassQuest.lua): the moment a class quest is done, and its turn-in
  { key = "classquest",  label = "class quests",          on = true, word = "Class quest" },
  -- 11 Dec 2026 (same file): the quests that open a raid or a dungeon - Drakefire Amulet, Seal of Ascension...
  { key = "attune",      label = "attunements and dungeon keys", on = true, word = "Attunement" },
}
M.TRIGGERS = TRIGGERS
M.WORDS = { manual = "By hand", share = "Share card" }    -- a share card (Share.lua) is no trigger: always by hand
for _, t in ipairs(TRIGGERS) do M.WORDS[t.key] = t.word end
--- A kind as people read it ("Level up"), whatever key the note carries.
function M.Word(reason) return M.WORDS[reason or ""] or tostring(reason or "?") end

local DEFAULTS = {
  sound = false,      -- a click, so you know it fired (the client only clicks for PrintScreen); 1.0: off to start
  gap = 8,            -- seconds between shots, so one loot burst is not forty pictures
  delay = 0.6,        -- let the client finish drawing the moment (the ding, the corpse, the loot)
  keep = 1000,        -- entries in the log (250 until 11 Dec 2026 - ns.KeepMore); the pictures are never touched
  candidEvery = 7 * 24 * 60 * 60,   -- a week, in seconds
  candidWindow = 45 * 60,           -- taken at a random moment inside this much play, not on login
  lootQuality = 4,    -- 4 = epic. 3 = rare, if you want more of them
  gems = false,       -- a gem is a component, not a keepsake (4 Oct 2026, Black Temple)
  clean = true,       -- the interface hidden for the instant of the shot (M.Clean), stray windows too (M.StraysOut)
  hdrShot = true,     -- HDR off for the instant of the shot when it is on (M.HdrOff) - nothing for anyone without HDR
  bossEvery = false,  -- true: every kill, as before 0.9.0; false: the first, and a fastest yet
  deathEvery = false, -- true: every death; false: the ones worth keeping (M.DeathWorthy)
  onThisDay = false,  -- at login: "a year ago today..." (M.OnThisDay); 1.0: off to start
  pins = "off",       -- the world map's pins: "mine" (this character's), "all", "off"; 1.0: off to start
  groupOthers = false, -- 1.0: someone ELSE's /bism group may start your countdown and your picture
}
for _, t in ipairs(TRIGGERS) do DEFAULTS[t.key] = t.on end
for k, v in pairs(DEFAULTS) do ns.DEFAULTS[k] = v end

--- WHAT 0.10.1 GAVE EVERYONE (Forever 1.0, 7 Nov 2026). Every setting a new install now starts without, and the
--- value the last version filled in when a save did not have it. Init.lua's ns.Forever10 writes these into an
--- EXISTING save, once, wherever it has nothing - so nobody who already had the addon loses a single switch.
ns.WAS = {
  loot = true, death = true, duel = true, zone = true, exalted = true, candid = true, gamba = true, group = true,
  sound = true, onThisDay = true, pins = "mine",
  groupOthers = true,   -- new in 1.0, but before it anyone's call already started yours
}

local function db() return ns.DB() end
local plain     -- below (a value the client may hide, made safe); declared here, used from here on
local realZone  -- below too

--------------------------------------------------------------- whose memory --
-- EACH CHARACTER HAS THEIR OWN (Arn, 21 Oct review). The log is the account's - one album, every
-- character in it - but a note never said WHO, so a year on the main's Ragnaros and the alt's looked the
-- same; and "a zone you have never seen" asked the whole account, so an alt never had a first time
-- anywhere the main had been. Now every note carries the character, and what a character has seen,
-- killed and done first is kept under their own name (d.chars[key]).

--- This character's key, or nil while the client still calls them "Unknown". Kept once known: a name does
--- not change mid-session. A client that names the realm: "Name-Realm", as always.
---
--- FOREVER NAMES NO REALM ANY MORE (1.60.1 Live Update 2, 21 Nov 2026: realm names and ids come back "" and 0,
--- for good). The realm fell back to "?" and every character woke up a stranger in their own album: an empty
--- book (first death and first mount again, places they live in "new", boss bests gone) and their own notes
--- filed under somebody else. So with no realm the key is the one this character ALREADY HAS (M.KeyFor): the
--- saves hold exactly one "Name-<realm>" = that one, kept for good - nothing is renamed, not one note
--- rewritten, and every API reader sees the same names it always did. Then the stray book the bug wrote
--- ("Name-?") is folded in once (M.FoldStray).
function M.Me()
  if M.me then return M.me end
  local name = plain(UnitName and UnitName("player"))
  local realm = plain(GetRealmName and GetRealmName())
  if type(name) ~= "string" or name == "" or name == (UNKNOWNOBJECT or "Unknown") then return nil end
  if type(realm) == "string" and realm ~= "" then
    M.me = name .. "-" .. realm
    return M.me
  end
  M.whole = M.Whole(name)
  M.me = M.KeyFor(name, M.whole)
  M.FoldStray(M.me, name)
  return M.me
end

--- The whole name ("Chainheal Ryangosling", GetUnitName(unit, false) - Forever's UnitName is the first name
--- only), or nil unless it is truly two words starting with the first name: a half-loaded answer is never
--- written down, because a book's owner (M.KeyFor) is compared against it for good.
function M.Whole(name)
  if not GetUnitName then return nil end
  local ok, whole = pcall(GetUnitName, "player", false)
  whole = ok and plain(whole) or nil
  if type(whole) ~= "string" or whole:sub(1, #name + 1) ~= name .. " " or not whole:find("%S", #name + 2) then
    return nil
  end
  return whole
end

--- Which key is this character's, with no realm to say. Every "Name-<realm>" the saves know - a book or a note;
--- the bug's "Name-?" and a new "Name-" do not count - is a candidate. A book that knows its owner's whole name
--- (`owner`, written once below) is only ever this character's if the whole names match: a new alt who shares a
--- first name never takes the main's book. One candidate = it. A book owned by this whole name = it, however many
--- others. None = a new character: "Name-". Two or more = no guess: "Name-" too (the old books stay as they are).
function M.KeyFor(name, whole)
  local d = db()
  local chars = type(d.chars) == "table" and d.chars or {}
  local pre = name .. "-"
  local seen, found = {}, {}
  local function look(key)
    if type(key) ~= "string" or seen[key] or key:sub(1, #pre) ~= pre then return end
    seen[key] = true
    local realm = key:sub(#pre + 1)
    if realm == "" or realm == "?" then return end
    local owner = M.Owner(chars[key])
    if owner and whole then
      if owner ~= whole then return end                -- another character's, who shares this first name
      found.owned = key
    end                                                -- (whole name not known this time: cannot rule it out)
    found[#found + 1] = key
  end
  for key in pairs(chars) do look(key) end
  for _, e in ipairs(type(d.log) == "table" and d.log or {}) do
    if type(e) == "table" then look(e.char) end
  end
  local key = found.owned or (#found == 1 and found[1]) or pre
  if whole and type(chars[key]) == "table" and chars[key].owner == nil then chars[key].owner = whole end
  return key
end

--- A book's owner (the whole name), or nil when it never knew one.
function M.Owner(book)
  local owner = type(book) == "table" and book.owner or nil
  return type(owner) == "string" and owner ~= "" and owner or nil
end

local function deep(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = deep(x) end
  return out
end

--- A first-time stamp from two books: the earliest (a number beats nothing; anything else keeps the one there).
local function earliest(a, b)
  if type(a) == "number" and type(b) == "number" then return math.min(a, b) end
  if a == nil then return b end
  return a
end

--- One book folded into another, in place. Places and firsts = both (a first keeps the EARLIEST time); a boss's
--- kills add up, its best = the fastest, its first kill = the earliest; the gamba = the biggest win. Anything
--- else the stray book has and this one does not comes along.
function M.MergeBook(into, from)
  for _, part in ipairs({ "zones", "firsts", "bosses" }) do
    into[part] = type(into[part]) == "table" and into[part] or {}
  end
  if type(from) ~= "table" then return into end
  for z, v in pairs(type(from.zones) == "table" and from.zones or {}) do into.zones[z] = earliest(into.zones[z], v) end
  for k, v in pairs(type(from.firsts) == "table" and from.firsts or {}) do into.firsts[k] = earliest(into.firsts[k], v) end
  for name, b in pairs(type(from.bosses) == "table" and from.bosses or {}) do
    local a = into.bosses[name]
    if type(a) ~= "table" then
      into.bosses[name] = deep(b)
    elseif type(b) == "table" then
      a.kills = (tonumber(a.kills) or 0) + (tonumber(b.kills) or 0)
      local ab, bb = tonumber(a.best), tonumber(b.best)
      a.best = (ab and bb) and math.min(ab, bb) or ab or bb
      a.first = earliest(a.first, b.first)
      local aa, ba = tonumber(a.at), tonumber(b.at)
      a.at = (aa and ba) and math.max(aa, ba) or aa or ba     -- the session clock of the latest kill (M.TWICE)
      for k, v in pairs(b) do if a[k] == nil then a[k] = deep(v) end end
    end
  end
  local ag, bg = tonumber(into.gambaBest), tonumber(from.gambaBest)
  if bg and (not ag or bg > ag) then into.gambaBest = bg end
  for k, v in pairs(from) do
    if into[k] == nil and k ~= "owner" then into[k] = deep(v) end
  end
  return into
end

--- THE STRAY BOOKS FOLD HOME (once, and again only if one comes back). What the realm bug wrote under "Name-?" -
--- and a "Name-" from before this character's key was found - is merged into `key`, and the notes taken under it
--- are this character's again. Nothing is thrown away: each stray book, as it was, and `key`'s book as it was
--- before, are kept in d.keptBeforeRealmFix. A save with no stray book costs one look at the log. -> notes moved
M.STRAY = { "?", "" }
function M.FoldStray(key, name)
  local d = db()
  local moved = 0
  for _, realm in ipairs(M.STRAY) do
    local stray = name .. "-" .. realm
    local chars = type(d.chars) == "table" and d.chars or nil
    local book = chars and chars[stray]
    local owner = M.Owner(book)
    -- a stray book that knows a whole name is folded only into that character (and never while ours is unknown)
    if stray ~= key and (not owner or owner == M.whole) then
      local notes = {}
      for _, e in ipairs(type(d.log) == "table" and d.log or {}) do
        if type(e) == "table" and e.char == stray then
          e.char = key
          notes[#notes + 1] = tonumber(e.at) or 0
        end
      end
      if type(book) == "table" or #notes > 0 then
        local kept = { stray = stray, into = key, at = (time and time()) or 0, notes = notes }
        if type(book) == "table" then
          local into = chars[key]
          kept.book, kept.before = book, deep(into)
          if type(into) ~= "table" then
            into = { zones = {}, bosses = {}, firsts = {} }
            M.MergeBook(into, book)
            chars[key] = into
          else
            M.MergeBook(into, book)
          end
          chars[stray] = nil                           -- kept whole in d.keptBeforeRealmFix, just below
        end
        d.keptBeforeRealmFix = type(d.keptBeforeRealmFix) == "table" and d.keptBeforeRealmFix or {}
        table.insert(d.keptBeforeRealmFix, kept)
        moved = moved + #notes
      end
    end
  end
  if moved > 0 then M.faceless = nil end
  return moved
end

--- This character's own book: { zones = {}, bosses = { [name] = { kills, best } }, firsts = {}, gambaBest }.
--- A nameless moment gets a throwaway one, so nothing is filed under the wrong person.
function M.Char()
  local key = M.Me()
  if not key then
    M.nobody = M.nobody or { zones = {}, bosses = {}, firsts = {} }
    return M.nobody
  end
  local d = db()
  d.chars = type(d.chars) == "table" and d.chars or {}
  local c = d.chars[key]
  if type(c) ~= "table" then
    c = { zones = {}, bosses = {}, firsts = {}, owner = M.whole }   -- the whole name, when Forever gave one
    d.chars[key] = c
    M.Inherit(c)
  end
  c.zones = type(c.zones) == "table" and c.zones or {}
  c.bosses = type(c.bosses) == "table" and c.bosses or {}
  c.firsts = type(c.firsts) == "table" and c.firsts or {}
  return c
end

--- THE OLD MEMORIES' OWNERS (Arn, 21 Oct 2026: "this level up is my rogue alt but it showed my main").
--- Before 0.9.0 a note kept no character - only its level and its time. But a character's level only
--- goes up: read in time order, a level-2 note between two level-15 notes is somebody else. So the
--- unclaimed notes fall into TRACKS (each joins the track whose level it can follow most closely, else
--- starts one), and a character, when it logs in, claims the track whose last level is the highest at or
--- below its own - the main takes the long one, the rogue the run of levels 1 to 5. The note then carries
--- that character for good. A note with no level (0) is left alone; nothing is ever given away twice.
function M.Tracks()
  local old = {}
  for _, e in ipairs(M.Log()) do
    if type(e) == "table" and e.char == nil and type(e.level) == "number" and e.level > 0 then old[#old + 1] = e end
  end
  table.sort(old, function(a, b) return (tonumber(a.at) or 0) < (tonumber(b.at) or 0) end)
  local tracks = {}
  for _, e in ipairs(old) do
    local best
    for _, t in ipairs(tracks) do
      if t.top <= e.level and (not best or t.top > best.top) then best = t end
    end
    if not best then best = { top = 0, notes = {} } tracks[#tracks + 1] = best end
    best.top = e.level
    best.notes[#best.notes + 1] = e
  end
  return tracks
end

function M.ClaimOld()
  local me = M.Me()
  local lvl = plain(UnitLevel and UnitLevel("player"))
  if not me or type(lvl) ~= "number" then return 0 end
  local pick
  for _, t in ipairs(M.Tracks()) do
    if t.top <= lvl and (not pick or t.top > pick.top) then pick = t end
  end
  if not pick then return 0 end
  for _, e in ipairs(pick.notes) do e.char = me end
  M.faceless = nil
  return #pick.notes
end

--- BOSS FACES FOR OLD NOTES (Arn, 21 Oct: "this one did not show the boss dying"). A kill noted from 0.9.0
--- on keeps the boss's npc id (from your target at the kill); an older one kept only the name. The first
--- time you target a creature of that name, its id is kept (db.faces) and the old postcard has its boss.
function M.BossName(e)
  if type(e) ~= "table" or e.reason ~= "boss" then return nil end
  local s = tostring(e.detail or "")
  if s:find("^SURVIVOR") or s:find("^ADVENT") then return nil end      -- BiS Shell's games: no creature
  s = s:gsub("^first kill: ", ""):gsub(" %- fastest yet.*$", "")
  return s ~= "" and s or nil
end

function M.Face(e)
  if type(e) ~= "table" then return nil end
  if tonumber(e.npc) then return tonumber(e.npc) end
  local name = M.BossName(e)
  local faces = db().faces
  return name and type(faces) == "table" and tonumber(faces[name]) or nil
end

--- The names of old bosses with no face yet (cached; nil'd when a note or a face arrives).
function M.Faceless()
  if M.faceless then return M.faceless end
  local set, faces = {}, type(db().faces) == "table" and db().faces or {}
  for _, e in ipairs(M.Log()) do
    local name = (type(e) == "table" and not e.npc) and M.BossName(e) or nil
    if name and not faces[name] then set[name] = true end
  end
  M.faceless = set
  return set
end

function M.LearnFace()
  local set = M.Faceless()
  if next(set) == nil then return nil, "no old boss without a face" end      -- the usual case: no client call
  local name = UnitName and plain(UnitName("target"))
  if type(name) ~= "string" or not set[name] then return nil, "not an old boss" end
  local npc = M.NpcOf(UnitGUID and UnitGUID("target"))
  if not npc then return nil, "not a creature" end
  local d = db()
  d.faces = type(d.faces) == "table" and d.faces or {}
  d.faces[name] = npc
  set[name] = nil
  ns.Print("%s - the old postcard has its boss now", ns.T.text("gold", name))
  return nil, "learnt " .. name .. "'s face"
end

--- THE OLD SHARED LIST OF PLACES goes to one character only: the one who most likely made it. Before
--- 0.9.0 every place went on one list for the whole account; given to everyone, an alt would never have a
--- first time anywhere the main had been, and given to nobody, the main would photograph home again.
--- The notes say which levels the account played at: a character at (or near) the highest of them is
--- the main, and takes the list. Everyone else starts their own map from nothing.
function M.Inherit(c)
  local d = db()
  if type(d.zones) ~= "table" or not next(d.zones) then return false end
  local top = 0
  for _, e in ipairs(type(d.log) == "table" and d.log or {}) do
    if type(e.level) == "number" and e.level > top then top = e.level end
  end
  local lvl = plain(UnitLevel and UnitLevel("player")) or 0
  if type(lvl) ~= "number" or lvl < top - 2 then return false end
  for name in pairs(d.zones) do c.zones[name] = true end
  d.zones = nil                                    -- claimed: one owner, and the shared list is gone
  return true
end

-- The client plays its camera click for the PrintScreen key, not for Screenshot() -- so a shot
-- taken by an addon is silent, and silence is indistinguishable from "it did not work". We make
-- our own, from SOUND KIT IDS ONLY: on the modern engine (WoW Forever) PlaySoundFile with a game
-- file path plays nothing AND reports success, which cost an evening in BiSGamba on 17 Sep 2026.
-- PlaySound(id) answers true or false there and is the honest way to ask.
-- THE CAMERA'S OWN SHUTTER FIRST (Arn, 5 Nov 2026, found in BiS Tools' sound explorer: REPORT_SCREENSHOT_CAMERA,
-- 230810 - "for bis memopries"); the old click and the rest stay behind it in case this client will not play it.
-- The effects channel, not Master: Master plays even with sound effects muted.
local CLICK = { 230810, 1115, 8959, 850, 839 }     -- first one this client admits to, then remembered
M.CLICK = CLICK
local clickId

local function click()
  if not db().sound or not PlaySound then return false end
  local channel = "SFX"
  if clickId then
    local ok, willPlay = pcall(PlaySound, clickId, channel)
    return ok and willPlay ~= false
  end
  for _, id in ipairs(CLICK) do
    local ok, willPlay = pcall(PlaySound, id, channel)
    if ok and willPlay ~= false then
      clickId = id
      return true
    end
  end
  clickId = false
  return false
end

--- The name the client will give the file it is about to write: WoWScrnShot_MMDDYY_HHMMSS.
--- Worked out at the moment of capture, not when the trigger fired, or it names the wrong second.
local function shotStem()
  local stamp = date and date("%m%d%y_%H%M%S") or tostring(time and time() or 0)
  return "WoWScrnShot_" .. stamp
end

M.Stem, M.Click = shotStem, click     -- the share card's picture (Share.lua) is named and clicks the same way

local function where()
  local zone = plain((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText())) or "?"
  local sub = plain(GetSubZoneText and GetSubZoneText()) or ""
  if sub ~= "" and sub ~= zone then return zone .. " - " .. sub end
  return zone
end

--- A value you may actually USE, or nil when the client is hiding it.
---
--- SOME ANSWERS ON THIS CLIENT ARE SECRET: they can be handed to a FontString and the client will
--- paint them, but READING one - arithmetic, comparison, `..`, tostring - is refused, and the
--- refusal is an error, not a nil. (This used to add "even asking whether it is truthy". Never
--- measured, and corrected 21 Sep 2026: EllesmereUI tests secret text for truth on purpose. This
--- guard never makes that test, so nothing below changes.) `ShouldUnitIdentityBeSecret` and
--- `ShouldUnitStatsBeSecret` are both in this client's API list, so a NAME and a LEVEL are both
--- things it can decide to hide.
---
--- It matters more here than anywhere else in this addon, because memories are taken WHILE
--- FIGHTING - a boss dying, dying yourself - which is exactly when the client hides the most. An
--- unguarded read throws inside the camera at the one moment worth a picture, and a secret that
--- got through would be written into the log and on into saved variables.
---
--- NOT YET MEASURED on this client: whether names and levels actually do go secret. The guard
--- costs nothing when they do not, and ForeverAuras 0.1.114 checks unit names exactly this way.
function plain(v)
  if v == nil then return nil end
  if issecretvalue then
    local asked, yes = pcall(issecretvalue, v)
    if asked and yes then return nil end
  end
  return v
end

--- Everyone who was there. A memory of a first kill is worth more with the names on it - and the
--- roster is NOT simply plain on this client, whatever the old comment here claimed.
--- WHOLE NAMES (Arn, 21 Oct 2026: "it should also show who was in the party so a year from now i can add
--- them to bis pal or invite them again"): Forever's UnitName is the first name only ("Chain" of "Chain
--- Healz") - an invite a year on needs the whole one, which GetUnitName(unit, false) gives. And the class,
--- for the colour. -> names, classes (the same order)
--- A group member's role as the game knows it (12 Dec 2026, Arn: "who was tank healer dps"): the role set in the group
--- (UnitGroupRolesAssigned: TANK / HEALER / DAMAGER), else a raid's main tank (GetRaidRosterInfo's tenth answer).
--- Never guessed from the class - a shaman, a druid, a paladin can be any of the three. nil when the game does not know.
M.ROLES = { TANK = true, HEALER = true, DAMAGER = true }
function M.Role(unit, raidIndex)
  if UnitGroupRolesAssigned then
    local ok, r = pcall(UnitGroupRolesAssigned, unit)
    r = ok and plain(r) or nil
    if type(r) == "string" and M.ROLES[r] then return r end
  end
  if raidIndex and GetRaidRosterInfo then
    local ok, _, _, _, _, _, _, _, _, _, role = pcall(GetRaidRosterInfo, raidIndex)
    if ok and plain(role) == "MAINTANK" then return "TANK" end
  end
  return nil
end
--- The guild's name as the game tells it now, or nil (12 Dec 2026, Arn: "also show guild name on the share").
function M.Guild()
  if not GetGuildInfo then return nil end
  local ok, g = pcall(GetGuildInfo, "player")
  g = ok and plain(g) or nil
  return (type(g) == "string" and g ~= "") and g or nil
end

local function party()
  local names, classes, roles, units = {}, {}, {}, {}
  local n = plain(GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, n do
    local unit = (raid and "raid" or "party") .. i
    if UnitExists and UnitExists(unit) and not (UnitIsUnit and UnitIsUnit(unit, "player")) then
      local who
      if GetUnitName then
        local ok, whole = pcall(GetUnitName, unit, false)
        who = ok and plain(whole) or nil
      end
      if type(who) ~= "string" or who == "" then who = UnitName and plain(UnitName(unit)) end
      if type(who) == "string" and who ~= "" then
        names[#names + 1] = (who:gsub("%-.*$", ""))
        local cls = UnitClass and plain(select(2, UnitClass(unit)))
        classes[#names] = type(cls) == "string" and cls or false
        roles[#names] = M.Role(unit, raid and i) or false
        units[#names] = unit
      end
    end
  end
  return names, classes, roles, units
end
M.Party = party

M.log = nil            -- set from the DB on login; kept here so tests can read it directly

local lastShot = 0

--- WHAT YOU WORE: the item ids in each slot, for the journal's postcard (Journal.lua dresses you in
--- them again). Ids only - a link is long, and the id is all a model needs.
M.SLOTS = { 1, 3, 5, 6, 7, 8, 9, 10, 15, 16, 17, 18, 19 }   -- the slots a model shows (no neck, rings, trinkets)
function M.Gear()
  if not GetInventoryItemLink then return nil end
  local out, n = {}, 0
  for _, slot in ipairs(M.SLOTS) do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    link = ok and plain(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if id then out[slot] = id n = n + 1 end
  end
  return n > 0 and out or nil
end

--- WHERE ON THE MAP: the client's map and your spot on it, out in the world (inside an instance the
--- client gives none, and the zone's name is the note).
--- (`unit`, `on` = somebody of your group, on that map)
function M.Spot(unit, on)
  local CM = C_Map
  if not (CM and CM.GetBestMapForUnit and CM.GetPlayerMapPosition) then return nil end
  local map = on
  if not map then
    local okM, best = pcall(CM.GetBestMapForUnit, "player")
    map = okM and plain(best)
  end
  if type(map) ~= "number" then return nil end
  local okP, pos = pcall(CM.GetPlayerMapPosition, map, unit or "player")
  if not (okP and pos and pos.GetXY) then return nil end
  local okX, x, y = pcall(pos.GetXY, pos)
  if not okX then return nil end
  x = plain(x)
  y = plain(y)
  if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) then return nil end
  return map, math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000
end

--- A creature's npc id from its GUID ("Creature-0-...-npcID-spawn"), or nil.
function M.NpcOf(guid)
  guid = plain(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

--- STAGE DIRECTIONS (23 Dec 2026). Arn: "i want to replay a memory with the information that we have ... it'll show their little guy
--- walking up to the quest giver to turn in", and later stand on that spot and watch it there. None of that is built; this only keeps
--- what a replay needs and nobody can fill in afterwards. entry.stage, every part missing when the client does not say:
---   v = 1; face = which way you looked (radians, 0 = north, + = left; the client gives none in a dungeon); inst = the dungeon's map id;
---   sex (2 man, 3 woman), form (shapeshift slot), mount = true, hour = the game's clock;
---   who, whoName = the creature you were dealing with (the quest giver's window, else your target): npc id and name;
---   cast = one per name in entry.with: { r = race, s = sex, x, y = where they stood on entry.map (out in the world only) }.
--- Read once, at the shot. `units` = party()'s fourth answer.
function M.Stage(units, map)
  local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return plain(a), plain(b) end
  end
  local s = { v = 1 }
  local face = ask(GetPlayerFacing)
  if type(face) == "number" then s.face = math.floor(face * 100 + 0.5) / 100 end
  if GetInstanceInfo and ask(IsInInstance) == true then
    local ok, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    id = ok and plain(id)
    if type(id) == "number" then s.inst = id end
  end
  s.sex = tonumber((ask(UnitSex, "player")))
  local form = tonumber((ask(GetShapeshiftForm)))
  if form and form > 0 then s.form = form end
  if ask(IsMounted) == true then s.mount = true end
  s.hour = tonumber((ask(GetGameTime)))
  for _, unit in ipairs({ "npc", "target" }) do
    local id = M.NpcOf((ask(UnitGUID, unit)))
    if id then
      local name = ask(UnitName, unit)
      s.who, s.whoName = id, type(name) == "string" and name or nil
      break
    end
  end
  for i, unit in ipairs(units or {}) do
    local _, race = ask(UnitRace, unit)
    local c = { r = type(race) == "string" and race or nil, s = tonumber((ask(UnitSex, unit))) }
    if map then
      local _, x, y = M.Spot(unit, map)
      c.x, c.y = x, y
    end
    s.cast = s.cast or {}
    s.cast[i] = c
  end
  return s
end

--- CLEAN SHOTS (Arn's yes, 21 Oct review): the interface out of the picture for the instant of the shot,
--- and back the moment the client says the picture is written - or after M.CLEAN_BACK seconds, whatever
--- happens. NOT SetUIVisibility, Alt+Z's own call: on the live client it is PROTECTED (Arn's BugGrabber,
--- the stress test, 21 Oct - "tried to call the protected function 'UNKNOWN()'"), and an addon's shot is
--- never a key press. The pcall around it said fine while the client refused it (solved.md). So the
--- interface is FADED instead - alpha is not a guarded property (action-bar faders change it in a fight) -
--- and comes back to the player's own alpha, not to 1.
M.CLEAN_BACK = 2
function M.Clean(on)
  local ui = UIParent
  if not (ui and ui.SetAlpha and ui.GetAlpha) then return false end
  if on then
    if M.uiHidden then return true end
    M.uiAlpha = ui:GetAlpha() or 1
    ui:SetAlpha(0)
    M.uiHidden = true
    M.StraysOut()
    M.MapOut()
    if C_Timer and C_Timer.After then C_Timer.After(M.CLEAN_BACK, function() M.Clean(false) end) end
    return true
  end
  if not M.uiHidden then return false end
  M.uiHidden = nil
  ui:SetAlpha(M.uiAlpha or 1)
  M.uiAlpha = nil
  M.StraysBack()
  M.MapBack()
  return true
end

--- THE MINIMAP'S ARROW (27 Nov 2026, Arn's clean picture: "top right there are minimap artifacts"). The client draws the
--- minimap's own pieces - your arrow above all - itself, past any alpha, so the faded interface left the arrow in the
--- corner. The minimap is HIDDEN for the instant instead, and shown again with the interface. Never in a fight while
--- it is protected (an addon's secure button on it makes it so): there the arrow stays rather than an error.
function M.MapOut()
  local map = Minimap
  if M.mapHid or not (map and map.Hide and map.IsShown) then return false end
  local okS, shown = pcall(map.IsShown, map)
  if not (okS and shown == true) then return false end
  if map.IsProtected and InCombatLockdown then
    local okP, prot = pcall(map.IsProtected, map)
    local okF, fight = pcall(InCombatLockdown)
    if (not okP or prot ~= false and prot ~= nil) and (not okF or fight ~= false) then return false end
  end
  if not pcall(map.Hide, map) then return false end
  M.mapHid = true
  return true
end

function M.MapBack()
  if not M.mapHid then return false end
  M.mapHid = nil
  local map = Minimap
  if map and map.Show then pcall(map.Show, map) end
  return true
end

--- THE STRAY WINDOWS (27 Nov 2026; spotted by emilien-puget in his PR #63, rebuilt here - Arn: "we look what they
--- suggest it but we build it ourselves"). A window that IGNORES its parent's alpha stays on screen when the clean shot
--- fades UIParent, and lands in the "clean" picture. Searching every window at every shot would cost a spike, and
--- "find them once" misses windows made later (Arn: "What if we install a new addon how would we find those new
--- windows"). So: ONE sweep at login for the windows that set it before we loaded, and a TRIPWIRE on the client's own
--- SetIgnoreParentAlpha - each widget type's shared method table, hooked once - that writes down any window that turns
--- it on afterwards, a new addon's or a window made on the spot. At the shot only that short list is faded, and each
--- comes back to its own alpha (if nobody changed it meanwhile). UNVERIFIED on Forever: `/bism probe stray` checks
--- the tripwire really fires there. A forbidden frame (an instance's nameplate) is never touched.
M.strays = setmetatable({}, { __mode = "k" })     -- weak: a window that goes away leaves the list by itself
M.STRAY_TYPES = { "Frame", "Button", "CheckButton", "StatusBar", "Slider", "EditBox", "ScrollFrame", "Cooldown",
                  "MessageFrame", "PlayerModel", "DressUpModel", "ModelScene" }

local function touchable(o)
  if type(o) ~= "table" then return false end
  local ok, forbidden = pcall(function() return o.IsForbidden and o:IsForbidden() end)
  return ok and not forbidden
end

--- The tripwire's catch: a window that turned "ignore my parent's alpha" on goes on the list.
function M.StrayHook(o, on)
  if on and touchable(o) then M.strays[o] = true end
end

--- Hook SetIgnoreParentAlpha on every widget type's shared method table, once. Answers how many tables were hooked
--- (0 = the client gives no shared tables: the login sweep alone then).
function M.Tripwire()
  if M.wired then return M.wired end
  M.wired = 0
  if not (CreateFrame and hooksecurefunc and getmetatable) then return 0 end
  local host = CreateFrame("Frame")
  if host.Hide then host:Hide() end
  local samples = { host }
  for _, kind in ipairs(M.STRAY_TYPES) do
    local ok, o = pcall(CreateFrame, kind, nil, host)
    if ok and o then samples[#samples + 1] = o end
  end
  local okT, t = pcall(host.CreateTexture, host)
  if okT and t then samples[#samples + 1] = t end
  local okF, f = pcall(host.CreateFontString, host)
  if okF and f then samples[#samples + 1] = f end
  local seen = {}
  for _, o in ipairs(samples) do
    local mt = getmetatable(o)
    local index = type(mt) == "table" and mt.__index
    if type(index) == "table" and not seen[index] and type(index.SetIgnoreParentAlpha) == "function" then
      seen[index] = true
      if pcall(hooksecurefunc, index, "SetIgnoreParentAlpha", M.StrayHook) then M.wired = M.wired + 1 end
    end
  end
  return M.wired
end

--- One walk over every window (and its pictures and words), at login: the strays that were set before we loaded.
function M.StraySweep()
  local walk = EnumerateFrames
  if type(walk) ~= "function" then return 0 end
  local n, f = 0, nil
  local function check(o)
    local ok, yes = pcall(function() return o.IsIgnoringParentAlpha and o:IsIgnoringParentAlpha() end)
    if ok and plain(yes) == true and touchable(o) then
      if not M.strays[o] then n = n + 1 end
      M.strays[o] = true
    end
  end
  while true do
    local ok, nxt = pcall(walk, f)
    if not ok or not nxt then break end
    f = nxt
    check(f)
    local okR, regions = pcall(function() return { f:GetRegions() } end)
    if okR then for _, r in ipairs(regions) do check(r) end end
  end
  M.swept = n
  return n
end

--- At the shot: every listed stray that is up and still ignores its parent goes out, its own alpha kept.
function M.StraysOut()
  M.strayAlpha = {}
  for o in pairs(M.strays) do
    pcall(function()
      if not (o:IsShown() and o:IsIgnoringParentAlpha()) then return end
      local a = plain(o:GetAlpha())
      if type(a) == "number" and a > 0 then M.strayAlpha[o] = a o:SetAlpha(0) end
    end)
  end
end
--- After it: each back to its own alpha - unless something else has changed it meanwhile.
function M.StraysBack()
  local kept = M.strayAlpha or {}
  M.strayAlpha = nil
  for o, a in pairs(kept) do
    pcall(function() if plain(o:GetAlpha()) == 0 then o:SetAlpha(a) end end)
  end
end

--- HDR-SAFE SHOTS (27 Nov 2026; emilien-puget's report, issue #62 / PR #63, rebuilt here): with the game's HDR output
--- on, a screenshot comes out washed out. For the instant of the shot HDR goes off - only for a player who has it on,
--- and only while `hdrShot` is on (the default: it does nothing for anyone else) - and back on the moment the picture
--- is written (SCREENSHOT_SUCCEEDED / _FAILED) or M.HDR_BACK s later. A short M.HDR_SETTLE wait lets the switch take
--- before the shutter. `db.hdrBack` is written while it is off, so a /reload in that second still turns it back on at
--- the next load. UNVERIFIED: whether the switch flashes the screen, and whether the client takes it in a fight.
M.HDR_CVAR, M.HDR_SETTLE, M.HDR_BACK = "HDROutput", 0.15, 1
M.SWEEP_AT = 5                                   -- seconds after entering the world: the stray windows' one sweep

local function cvarGet(name)
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if type(get) ~= "function" then return nil end
  local ok, v = pcall(get, name)
  return ok and plain(v) or nil
end
local function cvarSet(name, v)
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if type(set) ~= "function" then return false end
  local ok, done = pcall(set, name, v)
  return ok and done ~= false
end

--- Is the game's HDR output on?
function M.HdrOn()
  local v = cvarGet(M.HDR_CVAR)
  return v == "1" or v == 1 or v == true
end

--- Before the shutter: HDR off, if it is on and the setting allows. Answers true when it switched it.
function M.HdrOff()
  if db().hdrShot == false or M.hdrOff then return false end
  if not M.HdrOn() then return false end
  db().hdrBack = true                                   -- written first: a reload now still brings it back
  if not cvarSet(M.HDR_CVAR, "0") then db().hdrBack = nil return false end
  M.hdrOff = true
  return true
end

--- After it: HDR back on (only if we turned it off - this load or, `db.hdrBack`, the one before a reload).
function M.HdrBack()
  if not (M.hdrOff or db().hdrBack) then return false end
  M.hdrOff = nil
  db().hdrBack = nil
  return cvarSet(M.HDR_CVAR, "1")
end

--- THE SHUTTER, for every picture (M.Shoot and the share card): HDR off if it must be, a short wait for that to take,
--- then `fire` (the Screenshot and what goes with it); HDR back on after.
function M.Shutter(fire)
  local switched = M.HdrOff()
  local function go()
    fire()
    if switched and C_Timer and C_Timer.After then C_Timer.After(M.HDR_BACK, function() M.HdrBack() end) end
    if switched and not (C_Timer and C_Timer.After) then M.HdrBack() end
  end
  if switched and C_Timer and C_Timer.After then C_Timer.After(M.HDR_SETTLE, go) else go() end
  return switched
end

--- Take one, and write down why. Returns the entry, or nil and the reason it did not.
--- `from` is the asking addon's name, for a memory asked for through API.lua (else nil).
--- `extra`: fields for the note beyond the usual (a level that has just changed, a boss's npc id...).
--- Inside the player's gap between two pictures? (`M.Mark` starts the gap.) The share card (Share.lua) keeps it too.
function M.TooSoon()
  local now = (GetTime and GetTime()) or 0
  return lastShot > 0 and (now - lastShot) < (db().gap or 8)
end
function M.Mark() lastShot = (GetTime and GetTime()) or 0 end

--- A note into the log, newest first, the log kept to its length; an open journal and the map's pins follow.
function M.Keep(entry)
  local log = M.Log()
  table.insert(log, 1, entry)
  for i = #log, (db().keep or 1000) + 1, -1 do log[i] = nil end
  if ns.J and ns.J.Touch then ns.J.Touch() end
  if ns.Pins and ns.Pins.Update then pcall(ns.Pins.Update) end
  return entry
end

function M.Shoot(reason, detail, from, extra)
  local d = db()
  if d[reason] == false then return nil, "off" end
  if M.TooSoon() then return nil, "too soon" end
  M.Mark()

  -- A PICTURE OF A PLACE IS PROOF YOU HAVE BEEN THERE. Whatever the reason - a level, a boss, a
  -- candid - the zone goes on the list, so it is never later mistaken for somewhere new.
  M.SeeZone(realZone())

  -- (each asked on its own line: `UnitClass and UnitClass(...)` keeps one answer, and the token is the second)
  local class, race
  if UnitClass then class = select(2, UnitClass("player")) end
  if UnitRace then race = select(2, UnitRace("player")) end
  local with, withClass, withRole, units = party()
  local anyRole = false
  for _, r in pairs(withRole) do if r then anyRole = true end end
  local entry = {
    with = with,
    withClass = withClass,
    withRole = anyRole and withRole or nil,   -- (12 Dec 2026) only when somebody in the group has one
    role = M.Role("player"),
    guild = M.Guild(),
    reason = reason,
    detail = detail,
    zone = where(),
    level = plain(UnitLevel and UnitLevel("player")) or 0,
    at = (time and time()) or 0,
    from = from,
    char = M.Me(),
    class = plain(class),
    race = plain(race),
    gear = M.Gear(),
  }
  entry.map, entry.x, entry.y = M.Spot()
  local okS, stage = pcall(M.Stage, units, entry.map)
  entry.stage = okS and stage or nil                      -- (never in the way of a picture)
  -- `keepUI` (8 Nov 2026, BiS Shell's ADVENT.EXE through API.lua): this picture keeps the interface in - the game is
  -- ON the interface, and a clean shot photographed the world behind it. For the shot only, never on the note.
  local keepUI = type(extra) == "table" and extra.keepUI == true
  for k, v in pairs(type(extra) == "table" and extra or {}) do
    if k ~= "keepUI" then entry[k] = v end
  end

  local function capture()
    entry.file = shotStem()
    if d.clean and not keepUI then M.Clean(true) end
    M.Shutter(function()
      if Screenshot then pcall(Screenshot) end
      click()
      -- other addons hear it here, at the shutter, so the file name is on the note they get (API.lua)
      if ns.Announce then pcall(ns.Announce, "BiSMemories_Taken", entry) end
    end)
  end
  if C_Timer and C_Timer.After and (d.delay or 0) > 0 then
    C_Timer.After(d.delay, capture)
  else
    capture()
  end

  -- an open journal follows along rather than going stale behind you; the map's pins too
  return M.Keep(entry)
end

--- The log, created on first use. Kept in the DB so it survives a logout: the point of the addon
--- is the note beside the picture, and a note that dies with the session is no note at all.
function M.Log()
  local d = db()
  d.log = type(d.log) == "table" and d.log or {}
  M.log = d.log
  return d.log
end

---------------------------------------------------------------------- triggers --

--- IS THIS LOOT LINE MINE? CHAT_MSG_LOOT carries everyone's, and in a 25-man raid everyone's
--- epics is a picture every few seconds - Arn, mid-raid: "otherwise it takes for all purple loot".
---
--- Told apart by the client's own strings rather than by looking for "You", because those strings
--- are translated and the word for "you" is not: LOOT_ITEM_SELF is "You receive loot: %s." in
--- English and something else everywhere else. The %s and %d are turned back into captures, the
--- rest is escaped. If the client offers none of them - a harness, an odd build - the English
--- forms are the floor, so this degrades to "probably mine" rather than to "nothing is ever mine".
local NAMES = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
                "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF" }
local SELF, SELFKEY
local function selfPatterns()
  -- KEYED ON THE STRINGS THEMSELVES, not just "have we done this once". A plain cache is right
  -- for a client, where these never change - and wrong for anything that swaps them underneath,
  -- which is exactly what a test for a translated client does. Cheap, and it means the cache can
  -- never be the reason an answer is stale.
  local key = ""
  for _, n in ipairs(NAMES) do key = key .. "|" .. tostring(_G[n]) end
  if SELF and SELFKEY == key then return SELF end
  SELFKEY = key
  SELF = {}
  for _, name in ipairs(NAMES) do
    local fmt = _G[name]
    if type(fmt) == "string" then
      -- ONLY THE PART BEFORE THE ITEM. Matching the whole format meant matching its trailing full
      -- stop too, and a loot line without one stopped being mine - which is brittle for no gain:
      -- what makes a line mine is the words in front of the item ("You receive loot: "), and
      -- those are exactly what the translation changes.
      local prefix = fmt:match("^(.-)%%[sd]")
      if prefix and prefix ~= "" then
        SELF[#SELF + 1] = "^" .. prefix:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
      end
    end
  end
  if #SELF == 0 then
    SELF = { "^You receive loot:", "^You receive item:", "^You create:" }
  end
  return SELF
end

function M.LootIsMine(msg)
  if type(msg) ~= "string" then return false end
  for _, p in ipairs(selfPatterns()) do
    if msg:match(p) then return true end
  end
  return false
end

--- A GEM IS A COMPONENT, NOT A KEEPSAKE (4 Oct 2026).
---
--- Arn, in Black Temple: "bis memories tbc doing it on gems too much" - six pictures in ten
--- minutes, every one of them a gem. They were not drops. `LOOT_ITEM_CREATED_SELF` is "You create:
--- %s.", so a jewelcrafter CUTTING a gem loots it as far as this addon is concerned, and an epic
--- cut is an epic. He sat down mid-raid, cut three, cut three more, and got photographed each time.
---
--- A gem goes in a socket and is never looked at again. Nobody opens an album a year later to see
--- the Shadowsong Amethyst they put in a helm. So a gem is not a memory however it arrives - cut,
--- dropped, or bought - and the switch is there for the one person who disagrees.
---
--- Asked by CLASS ID and not by the word "Gem", for the same reason `LootIsMine` reads the client's
--- own strings: the type NAME is translated and the number is not. GetItemInfoInstant answers from
--- the id without a server round trip, so a gem cut in a raid is judged the moment it is made,
--- which is exactly when the cache would otherwise be empty.
local function isGem(link)
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if instant then
    local ok, _, _, _, _, _, classID = pcall(instant, link)
    if ok and type(classID) == "number" then
      return classID == ((Enum and Enum.ItemClass and Enum.ItemClass.Gem) or 3)
    end
  end
  -- the English type name is the floor, not the answer: better than nothing on a client with no
  -- instant lookup, and wrong on a French one, which is why it is never asked first
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if getInfo then
    local ok, _, _, _, _, _, itemType = pcall(getInfo, link)
    if ok and itemType == "Gem" then return true end
  end
  return false
end
M.IsGem = isGem

--- Is this loot line worth a picture? MINE, at the quality you set - plus ANYONE'S legendary,
--- because an orange dropping is the room's memory and not just the winner's.
function M.LootWorthy(msg)
  if type(msg) ~= "string" then return nil end
  local link = msg:match("|c%x+|Hitem:.-|h%[.-%]|h|r") or msg:match("|Hitem:.-|h%[.-%]|h")
  if not link then return nil end
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then return nil end
  -- MINE FIRST, a string match that asks the client nothing: in a 40-man most loot lines are other
  -- people's, and for those only a legendary matters - one question, then done (the cost budget holds it)
  local mine = M.LootIsMine(msg)
  local ok, _, _, quality = pcall(getInfo, link)
  if not ok or type(quality) ~= "number" then return nil end
  if not mine and quality < 5 then return nil end
  -- BEFORE the legendary line, deliberately: a legendary gem would still be a gem, and the point
  -- of the switch is that gems are not what anyone opens an album for
  if not db().gems and isGem(link) then return nil end
  if quality >= 5 then return link, quality end      -- a legendary is everyone's news
  if quality < (db().lootQuality or 4) then return nil end
  return link, quality
end

---------------------------------------------------------------- the candid --
--
-- One unposed picture a week. Everything else in this addon fires on a moment you already know is
-- worth keeping -- the ding, the kill, the drop. This one fires when nothing in particular is
-- happening, which is the half of a year in a game that nobody ever photographs: standing in a
-- bank, halfway across a zone, waiting on a summon.
--
-- Deliberately NOT on login: that would be the same loading screen fifty-two times. It picks a
-- random moment inside the next stretch of play instead.

--- Is a week up? Split out so the suite can drive a year in a millisecond.
function M.CandidDue(now)
  local d = db()
  if not d.candid then return false end
  now = now or (time and time()) or 0
  local last = tonumber(d.candidLast) or 0
  if last == 0 then return true end
  return (now - last) >= (d.candidEvery or (7 * 24 * 60 * 60))
end

--- Book this session's candid, if one is owed. Returns the delay it chose, or nil.
function M.ArmCandid()
  local d = db()
  if M.candidArmed or not M.CandidDue() then return nil end
  local window = d.candidWindow or (45 * 60)
  local wait = math.random(60, math.max(120, window))
  M.candidArmed = true
  local function fire()
    local e = M.Shoot("candid", "just a week going by")
    if e then
      d.candidLast = (time and time()) or 0
      M.candidArmed = false
    elseif C_Timer and C_Timer.After then
      C_Timer.After(30, fire)          -- refused by the gap: the moment can wait half a minute
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(wait, fire)
  else
    fire()
  end
  return wait
end

--------------------------------------------------------------------- the rest --

--- WHERE YOU HAVE BEEN, written down whether or not a picture is taken. Arn, 24 Sep: "memories is
--- taking too many screenshots of places that i have already been at".
---
--- His saved file said why, after days of play: `zones = { ["Thunder Bluff"] = true }` - ONE - and
--- a log whose entries were all taken on Zephras Isle. The list was only ever written at the
--- moment the camera decided to fire, so every zone he entered while ZONE_CHANGED_NEW_AREA was
--- quiet (and on this client it is quiet a lot) went unrecorded. The next time that event did
--- speak up there, the place was "new" - and he got a photograph of somewhere he had been all week.
---
--- So the list is fed from every event that knows where you are, and from every picture taken
--- anywhere. Learning is free; only the camera is rationed.
function M.SeeZone(name)
  name = plain(name)
  if type(name) ~= "string" or name == "" or name == "?" then return nil end
  local zones = M.Char().zones                      -- this character's map, not the account's (0.9.0)
  if zones[name] then return nil end
  zones[name] = true
  return name
end

--- The real zone, as a name that can be compared. Everywhere else in this file a client value is
--- scrubbed; the one place that used one as a TABLE KEY took it raw, and a secret key is a new
--- object every time it is asked for - so a zone whose name came back hidden could never match
--- itself again, and was "new" on every single crossing.
function realZone()
  return plain((GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()))
end
M.RealZone = realZone

-- AND A CEILING, because a client that hides a name or forgets to fire is not something this
-- addon can fix from the inside. Three zone pictures in one session is a good day's exploring;
-- the fortieth is a bug with a camera. Learning still has no limit - only the shutter.
M.zoneShots = 0
local ZONE_MAX = 3

--- A zone this character has never been photographed in. The very first zone the addon ever sees
--- is only remembered, not shot: otherwise installing it somewhere you have lived for a year
--- produces a picture of your own bank.
function M.NewZone(name)
  name = plain(name)
  if type(name) ~= "string" or name == "" then return nil end
  local known = next(M.Char().zones) ~= nil
  if not M.SeeZone(name) then return nil, "been here" end
  if not known then return nil, "the first place it ever saw" end
  if M.zoneShots >= ZONE_MAX then return nil, "enough new places for one session" end
  M.zoneShots = M.zoneShots + 1
  return name
end

--- NOT THE INSTANT YOU CROSS (Arn, 13 Nov 2026: "maybe we dont immediately take a screen shot entering a new area").
--- ZONE_CHANGED_NEW_AREA speaks the moment a border or a loading screen is passed, while the world is still drawing in
--- around you - the picture caught half-loaded ground and asked the graphics card for a shot at its busiest. So the
--- new place waits `M.ZONE_SETTLE` seconds and is taken only if you are still there: flying straight through a corner
--- of a zone is no memory of it. The place is written down either way (M.NewZone did that).
M.ZONE_SETTLE = 6
function M.SettleZone(zone)
  if not (C_Timer and C_Timer.After) then return M.Shoot("zone", zone) end
  C_Timer.After(M.ZONE_SETTLE, function()
    if realZone() ~= zone then return end            -- gone on already
    M.Shoot("zone", zone)
  end)
  return nil, "settling"
end

--- The client's own sentence, turned into a Lua pattern.
---
--- Two shapes exist and BOTH are real: "%s has defeated %s in a duel" on TBC, and
--- "%1$s has defeated %2$s in a duel" on WoW Forever (seen in game 18 Sep 2026). The positional
--- form is not decoration -- it lets a translator swap the order of the names -- and a builder
--- that only knows %s turns %1$s into %1, which Lua reads as a capture back-reference and throws
--- "invalid capture index" on every system message the client prints.
---
--- Returns the pattern and, for each capture in reading order, which ARGUMENT it is: so
--- "%2$s has fled from %1$s" still tells us the winner is the second name in the sentence.
local patternCache = {}
function M.Pattern(fmt)
  if type(fmt) ~= "string" then return nil end
  if patternCache[fmt] then return patternCache[fmt][1], patternCache[fmt][2] end
  local order, n = {}, 0
  local body = fmt:gsub("%%(%d)%$s", function(idx)
    n = n + 1
    order[n] = tonumber(idx)
    return "\1"
  end)
  if n == 0 then
    body = body:gsub("%%s", function()
      n = n + 1
      order[n] = n
      return "\1"
    end)
  end
  body = body:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")   -- escape the magic, % included
  body = body:gsub("\1", "(.+)")
  local pat = "^" .. body .. "$"
  patternCache[fmt] = { pat, order }
  return pat, order
end

--- Did the player just win a duel? The client's own sentence decides, so it stays right in any
--- language and in either placeholder style.
function M.DuelWon(msg)
  if type(msg) ~= "string" then return nil end
  local me = UnitName and UnitName("player")
  if not me then return nil end
  for _, fmt in ipairs({ _G.DUEL_WINNER_KNOCKOUT, _G.DUEL_WINNER_RETREAT }) do
    local pat, order = M.Pattern(fmt)
    if pat then
      local caps = { msg:match(pat) }
      if #caps > 0 then
        local args = {}
        for i, cap in ipairs(caps) do args[order[i] or i] = cap end
        if args[1] == me then return args[2] or "a duel" end
      end
    end
  end
  return nil
end

--- Exalted. The standing's own name comes from the client (FACTION_STANDING_LABEL8), so this does
--- not hard-code the English word.
---
--- TWO PLACES IT CAN SAY SO (21 Oct review): the reputation line on CHAT_MSG_COMBAT_FACTION_CHANGE,
--- and the standing line - "You are now %s with %s." (FACTION_STANDING_CHANGED) - which the client may
--- print as a SYSTEM line instead. Which one Forever uses is UNVERIFIED: both are heard (`/bism heard`).
--- Answers the line to keep: "Exalted with Thunder Bluff" from the standing line, else the line itself.
function M.WentExalted(msg)
  if type(msg) ~= "string" then return nil end
  local exalted = _G.FACTION_STANDING_LABEL8
  if type(exalted) ~= "string" then return nil end
  local pat, order = M.Pattern(_G.FACTION_STANDING_CHANGED)
  if pat then
    local caps = { msg:match(pat) }
    if #caps > 0 then
      local args = {}
      for i, cap in ipairs(caps) do args[order[i] or i] = cap end
      if args[1] == exalted then return ("%s with %s"):format(exalted, tostring(args[2] or "?")) end
      return nil                                       -- the standing line, and not exalted
    end
  end
  if not msg:find(exalted, 1, true) then return nil end
  return msg
end

---------------------------------------------------------------- the bosses --
-- THE FIRST KILL, AND A FASTEST YET (Arn, 21 Oct review: every kill photographed every week fills the
-- album with the same boss). A boss is a memory the first time THIS character kills it - and again
-- only when the kill is the fastest yet, timed from the client's ENCOUNTER_START. `/bism every boss`
-- (d.bossEvery) puts every kill back.
M.fights = {}            -- encounter id -> when it started (GetTime), while it lasts
M.fighting = nil         -- the name of the fight in progress, for a death inside it

function M.BossStart(id, name)
  id, name = plain(id), plain(name)
  if id then M.fights[id] = (GetTime and GetTime()) or 0 end
  M.fighting = type(name) == "string" and name or "a boss"
end

--- A kill heard (ENCOUNTER_END with success, or BOSS_KILL): the memory to take, or nil and why not.
--- The two events can both come for one kill: the second, inside M.TWICE seconds, only adds its time.
M.TWICE = 30
function M.BossKill(name, id, guid)
  name = type(name) == "string" and name or "a boss"
  local now = (GetTime and GetTime()) or 0
  local started = id and M.fights[id]
  if id then M.fights[id] = nil end
  M.fighting = nil
  local secs = started and math.max(0, now - started) or nil
  local b = M.Char().bosses
  local rec = type(b[name]) == "table" and b[name] or nil
  local npc = M.NpcOf(guid)
  if rec and rec.at and now - rec.at < M.TWICE and now >= rec.at then
    if secs and not rec.best then rec.best = secs end          -- the same kill, its time arriving late
    return nil, "the same kill"
  end
  local extra = { npc = npc, secs = secs }
  -- a boss's memory keeps what dropped in the minute after it (M.WatchCargo - the share card's CARGO)
  local function shot(detail)
    local e, why = M.Shoot("boss", detail, nil, extra)
    if e then M.WatchCargo(e) end
    return e, why
  end
  if not rec then
    b[name] = { kills = 1, best = secs, at = now, first = (time and time()) or 0 }
    return shot("first kill: " .. name)
  end
  rec.kills, rec.at = (rec.kills or 0) + 1, now
  if secs and rec.best and secs < rec.best - 1 then
    rec.best = secs
    return shot(("%s - fastest yet, %d:%02d"):format(name, math.floor(secs / 60), math.floor(secs % 60)))
  end
  if secs and not rec.best then rec.best = secs end
  if db().bossEvery then return shot(name) end
  return nil, "killed before"
end

---------------------------------------------------------------- the cargo --
-- WHAT DROPPED (8 Nov 2026, the share card's CARGO line - Arn: "maybe all the loot that dropped"). A boss's memory
-- keeps the items seen in the M.CARGO_FOR seconds after it: every loot line in chat (anyone's - what dropped, not only
-- what you won) and the loot window's slots. Links, each item once, M.CARGO_MAX at most. Every value plain-checked,
-- every client call pcalled; a loot line is string work only (a raid's loot storm asks the client nothing more - the
-- minute is ended by a timer, not by asking the time on every line).
M.CARGO_FOR, M.CARGO_MAX = 60, 8
M.cargo = nil            -- { entry = the boss's memory } while its minute lasts

function M.WatchCargo(entry)
  if type(entry) ~= "table" then return nil end
  local c = { entry = entry }
  M.cargo = c
  if C_Timer and C_Timer.After then
    C_Timer.After(M.CARGO_FOR, function() if M.cargo == c then M.cargo = nil end end)
  end
  return c
end

--- An item link out of `text` (a loot line, a loot slot's link) onto the boss's memory. -> true when one was added.
function M.AddCargo(text)
  local c = M.cargo
  if not c then return false end
  local e = c.entry
  if type(e.cargo) == "table" and #e.cargo >= M.CARGO_MAX then return false end
  text = plain(text)
  if type(text) ~= "string" then return false end
  local link = text:match("|c%x+|Hitem:.-|h%[.-%]|h|r") or text:match("|Hitem:.-|h%[.-%]|h")
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then return false end
  e.cargo = type(e.cargo) == "table" and e.cargo or {}
  for _, x in ipairs(e.cargo) do
    if tonumber(tostring(x):match("item:(%d+)")) == id then return false end
  end
  e.cargo[#e.cargo + 1] = link
  return true
end

--- The loot window, opened in a boss's minute: every slot's link. -> how many were added.
function M.LootWindow()
  if not M.cargo then return 0 end
  local okN, n = pcall(function() return GetNumLootItems and GetNumLootItems() end)
  n = okN and plain(n) or nil
  if type(n) ~= "number" then return 0 end
  local added = 0
  for i = 1, math.min(n, 20) do
    local ok, link = pcall(GetLootSlotLink, i)
    if ok and M.AddCargo(link) then added = added + 1 end
  end
  return added
end

---------------------------------------------------------------- the deaths --
-- A DEATH WORTH KEEPING (21 Oct review: one bad night of wipes was a dozen pictures). Kept: a player
-- killed you, or one of your BiS Tools rivals, or a boss killed you for the first time (M.FirstBossDeath), or it is this character's
-- first death ever. Who killed you comes from the client's death recap (C_DeathRecap - BiS Tools reads
-- the same, and measured it plain on Forever, 12 Oct). `/bism every death` (d.deathEvery) keeps them all.

--- The killer: name, whether a player, and the npc id - from the recap's newest hit, every field asked.
function M.Killer()
  local D = C_DeathRecap
  if not (D and D.GetRecapEvents) then return nil end
  local ok, events = pcall(D.GetRecapEvents)
  if not ok or type(events) ~= "table" or plain(events) == nil then return nil end
  local hit = events[1]
  if type(hit) ~= "table" or plain(hit) == nil then return nil end
  local okN, name = pcall(function() return plain(hit.sourceName) end)
  local okG, guid = pcall(function() return plain(hit.sourceGUID) end)
  name = okN and type(name) == "string" and name or nil
  guid = okG and type(guid) == "string" and guid or nil
  if not name then return nil end
  return name, guid and guid:find("^Player%-") ~= nil or false, M.NpcOf(guid)
end

--- Is this name one of your rivals in BiS Tools? Asked through its API (version 2), never its insides.
function M.Rival(name)
  local api = rawget(_G, "BiSToolsAPI")
  if type(api) ~= "table" or api.major ~= 1 or type(api.IsRival) ~= "function" then return false end
  local ok, yes = pcall(api.IsRival, name)
  return ok and yes == true
end

--- The death's memory, or nil and why not.
--- A battleground or an arena: where dying to a player is the whole evening (Arn, 21 Oct 2026, looking at
--- seventeen Darkspear Islands deaths in one album: "these are a lot of screenshots for a battleground").
function M.PvP()
  if not IsInInstance then return false end
  local ok, _, kind = pcall(IsInInstance)
  kind = ok and plain(kind)
  return kind == "pvp" or kind == "arena"
end

--- ONE DEATH A BOSS (13 Dec 2026, Arn, six "died fighting Kathris the Haunted" in one night: "too many memories of
--- deaths"; his pick: the first death per boss). The first time a boss kills this character is kept, never again -
--- stamped in the book's firsts as "death:<boss>" (so it folds with the book like every first). A death before this
--- rule counts too: this character's own "died fighting <boss>" note in the log stamps it, so the old nights do not
--- buy a boss one more. `/bism every death` still keeps them all. True = keep this one.
function M.FirstBossDeath(c, boss)
  local key = "death:" .. boss
  if c.firsts[key] then return false end
  local me, said = M.Me(), "died fighting " .. boss
  for _, e in ipairs(M.Log()) do
    if type(e) == "table" and e.reason == "death" and e.detail == said and (e.char == nil or e.char == me) then
      c.firsts[key] = e.at or 0
      return false
    end
  end
  c.firsts[key] = (time and time()) or 0
  return true
end

function M.Death()
  local c = M.Char()
  local killer, isPlayer, npc = M.Killer()
  local extra = { killer = killer, npc = npc }
  if killer and M.Rival(killer) then return M.Shoot("death", "killed by your rival " .. killer, nil, extra) end
  -- in a battleground only a rival's kill is a memory - not the first death, not "killed by a player"
  if M.PvP() then return nil, "a battleground death - only a rival's kill is kept there" end
  local first = not c.firsts.death
  c.firsts.death = c.firsts.death or ((time and time()) or 0)
  if killer and isPlayer then return M.Shoot("death", "killed by " .. killer, nil, extra) end
  if M.fighting then
    if db().deathEvery or M.FirstBossDeath(c, M.fighting) then
      return M.Shoot("death", "died fighting " .. M.fighting, nil, extra)
    end
    if not first then return nil, "died to " .. M.fighting .. " before" end
  end
  if first then return M.Shoot("death", "your first death" .. (killer and (" - " .. killer) or ""), nil, extra) end
  if db().deathEvery then return M.Shoot("death", killer and ("killed by " .. killer) or where(), nil, extra) end
  return nil, "not a death worth keeping"
end

---------------------------------------------------------------- the firsts --
-- FIRSTS (21 Oct review): a new mount, and learning to ride. Which event this client sends for a mount
-- is UNVERIFIED (NEW_MOUNT_ADDED on a client with a mount journal, COMPANION_LEARNED on one with
-- companions): both are heard, and `/bism heard` says which came. Riding by its spells' ids (TBC's:
-- Apprentice 33388, Journeyman 33391, Expert 34090, Artisan 34091 - UNVERIFIED on Forever), or a learnt
-- spell whose name says Riding.
M.RIDING = { [33388] = true, [33391] = true, [34090] = true, [34091] = true }
M.LEVEL_CAP = 60

function M.Mount()
  local c = M.Char()
  local first = not c.firsts.mount
  c.firsts.mount = c.firsts.mount or ((time and time()) or 0)
  return M.Shoot("first", first and "your first mount" or "a new mount")
end

function M.Learnt(spellID)
  spellID = plain(spellID)
  if type(spellID) ~= "number" then return nil, "no spell" end
  local name
  local getName = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
  if getName then
    local ok, n = pcall(getName, spellID)
    name = ok and plain(n)
  end
  local riding = M.RIDING[spellID] or (type(name) == "string" and name:find("Riding", 1, true))
  if not riding then return nil, "not riding" end
  local c = M.Char()
  local key = "riding" .. spellID
  if c.firsts[key] then return nil, "learnt before" end
  c.firsts[key] = (time and time()) or 0
  return M.Shoot("first", "learned to ride" .. (type(name) == "string" and (" - " .. name) or ""))
end

---------------------------------------------------------------- the gamba --
-- YOUR BIGGEST WIN (21 Oct review): BiS Gamba tells every listener when a round is settled
-- (BiSGambaAPI, "BiSGamba_RoundEnded"); a win bigger than any this character had before is a memory.
function M.GambaRound(p)
  if type(p) ~= "table" then return nil, "no round" end
  local me = plain(UnitName and UnitName("player"))
  local winner, amount = p.winner, tonumber(p.amount)
  if type(winner) ~= "string" or type(me) ~= "string" or not amount or amount <= 0 then return nil, "no win" end
  if winner ~= me and not winner:find("^" .. me:gsub("(%W)", "%%%1") .. "[%- ]") then return nil, "not yours" end
  local c = M.Char()
  if amount <= (tonumber(c.gambaBest) or 0) then return nil, "won bigger before" end
  c.gambaBest = amount
  return M.Shoot("gamba", ("won %dg from %s - your biggest yet"):format(amount, tostring(p.loser or "?")))
end

function M.HookGamba()
  local api = rawget(_G, "BiSGambaAPI")
  if M.gambaHooked or type(api) ~= "table" or api.major ~= 1 or type(api.RegisterCallback) ~= "function" then return false end
  M.gambaHooked = pcall(api.RegisterCallback, ADDON, "BiSGamba_RoundEnded", function(_, p) M.GambaRound(p) end) and true
  return M.gambaHooked
end

local EVENTS = {
  "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED",     -- the old name and the modern one
  "BOSS_KILL", "ENCOUNTER_START", "ENCOUNTER_END",
  "NEW_MOUNT_ADDED", "COMPANION_LEARNED", "LEARNED_SPELL_IN_TAB",
  "CHAT_MSG_LOOT", "ACHIEVEMENT_EARNED", "PLAYER_DEAD",
  "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
  "CHAT_MSG_SYSTEM", "CHAT_MSG_COMBAT_FACTION_CHANGE",
  "PLAYER_ENTERING_WORLD",
  "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED",
  "PLAYER_TARGET_CHANGED",                       -- an old boss note's face (M.LearnFace)
  "LOOT_OPENED",                                 -- a boss's loot window: its cargo (M.LootWindow)
}
M.EVENTS = EVENTS

------------------------------------------------------------------- breadcrumbs --

-- WHAT IT HEARD, AND WHAT IT DECIDED. 19 Sep 2026: an album with one picture in it, and no way to
-- tell the two explanations apart - "nothing worth remembering happened" and "the event never
-- arrived". The saved variables held the answer by accident (no `zones` key at all, so
-- ZONE_CHANGED_NEW_AREA had never once fired), but reading that needs a file and a person who
-- knows what is missing.
--
-- So the camera keeps a note of every event it hears and the verdict it returned. Session only,
-- deliberately: this answers "is it working NOW", and a persisted list would just be one more
-- thing to migrate. Same trick as BiSProbe's phase breadcrumbs, which found the forbidden action
-- in one reload.
M.heard = {}          -- event name -> how many times this session
M.recent = {}         -- newest first: { event, why, at }
M.RECENT_KEEP = 20

local function breadcrumb(event, entry, why)
  M.heard[event] = (M.heard[event] or 0) + 1
  local verdict = entry and "TOOK ONE" or (why or "ignored")
  -- The same thing twice running is one line with a count. Fifteen loot lines in a quiet evening
  -- printed six identical rows and pushed everything else off the top, which is how a diagnostic
  -- stops being read.
  local top = M.recent[1]
  if top and top.event == event and top.why == verdict then
    top.n = (top.n or 1) + 1
    top.at = (time and time()) or top.at
    return
  end
  table.insert(M.recent, 1, {
    event = event,
    why = verdict,
    n = 1,
    at = (time and time()) or 0,
  })
  for i = #M.recent, M.RECENT_KEEP + 1, -1 do M.recent[i] = nil end
end

--- Every event the camera registered for that has NOT arrived once this session. The useful half:
--- a name on this list is either an event this client does not send, or a thing that simply has
--- not happened yet - and knowing which is which is a question for the person, not the addon.
function M.Unheard()
  local out = {}
  for _, e in ipairs(EVENTS) do
    if not M.heard[e] then out[#out + 1] = e end
  end
  return out
end

--- One event, turned into a memory or ignored. Split out from the frame so the suite can drive it
--- with no client at all.
---
--- WHAT THE CLIENT HIDES IS TAKEN OUT FIRST. On Forever an event's text can arrive SECRET - a
--- system line, a loot line, a boss's name - and reading one is an error, not a nil. Arn, 21 Sep,
--- in a dungeon: "attempt to index local 'msg' (a secret string value)" in DuelWon, from a
--- CHAT_MSG_SYSTEM that happened to be secret. Every parser below reads its argument, so each
--- secret argument becomes nil before any of them sees it: the duel check then answers "not a
--- duel", and a boss kill with a hidden name still gets its picture, as "a boss". Only what could
--- not be read is lost. M.hidden counts it, per event, for /memories heard.
M.hidden = {}
local function hiddenValue(v)
  if v == nil or not issecretvalue then return false end
  local ok, yes = pcall(issecretvalue, v)
  return (ok and yes) and true or false
end
function M.OnEvent(event, ...)
  local n, args, scrubbed = select("#", ...), { ... }, false
  for i = 1, n do
    if hiddenValue(args[i]) then args[i] = nil; scrubbed = true end
  end
  if scrubbed then M.hidden[event] = (M.hidden[event] or 0) + 1 end
  local entry, why = M.Decide(event, unpack(args, 1, n))
  if scrubbed and not entry then why = "hidden by the client" end
  breadcrumb(event, entry, why)
  return entry, why
end

--- The decision itself, with no note-keeping in it.
function M.Decide(event, ...)
  if event == "PLAYER_LEVEL_UP" or event == "PLAYER_LEVEL_CHANGED" then
    -- THE NEW LEVEL (21 Oct review): PLAYER_LEVEL_UP says it first; PLAYER_LEVEL_CHANGED says the OLD
    -- level first and the new one second - reading its first answer wrote "level 9" on the ding to 10
    local lvl = event == "PLAYER_LEVEL_CHANGED" and select(2, ...) or select(1, ...)
    lvl = tonumber(lvl) or plain(UnitLevel and UnitLevel("player"))
    local detail = "level " .. tostring(lvl or "?")
    if lvl == M.LEVEL_CAP then detail = ("level %d - the top!"):format(lvl) end
    return M.Shoot("levelup", detail, nil, { level = tonumber(lvl) })

  elseif event == "ENCOUNTER_START" then
    local id, name = ...
    M.BossStart(id, name)
    return nil, "a fight begins"

  elseif event == "BOSS_KILL" then
    local id, name = ...
    return M.BossKill(name, id, UnitGUID and UnitGUID("target"))

  elseif event == "ENCOUNTER_END" then
    local id, name, _, _, success = ...
    if success ~= 1 and success ~= true then                          -- a wipe is not a memory
      if id then M.fights[id] = nil end
      M.fighting = nil
      return nil, "wipe"
    end
    local guid = (UnitGUID and (UnitGUID("boss1") or UnitGUID("target"))) or nil
    return M.BossKill(name, id, guid)

  elseif event == "CHAT_MSG_LOOT" then
    local msg = select(1, ...)
    if M.cargo then M.AddCargo(msg) end               -- a boss's minute: what dropped goes on its memory
    local link = M.LootWorthy(msg)
    if not link then return nil, "not worthy" end
    return M.Shoot("loot", link)

  elseif event == "ACHIEVEMENT_EARNED" then
    local id = select(1, ...)
    local name
    if GetAchievementInfo then
      local ok, _, title = pcall(GetAchievementInfo, id)
      if ok then name = title end
    end
    return M.Shoot("achievement", tostring(name or id or "?"))

  elseif event == "PLAYER_DEAD" then
    return M.Death()

  elseif event == "NEW_MOUNT_ADDED" or event == "COMPANION_LEARNED" then
    if event == "COMPANION_LEARNED" and select(1, ...) ~= nil and select(1, ...) ~= "MOUNT" then
      return nil, "a companion, not a mount"
    end
    return M.Mount()

  elseif event == "LEARNED_SPELL_IN_TAB" then
    return M.Learnt(select(1, ...))

  elseif event == "ZONE_CHANGED_NEW_AREA" then
    local zone, why = M.NewZone(realZone())
    if not zone then return nil, why or "been here" end
    return M.SettleZone(zone)

  -- THE QUIET ONES, which only ever teach it where you are. They fire on crossings the big one
  -- misses - and every zone written down here is a picture NOT taken later for somewhere you
  -- already know.
  elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
    local learnt = M.SeeZone(realZone())
    return nil, learnt and ("noted " .. learnt) or "already known"

  elseif event == "CHAT_MSG_SYSTEM" then
    local msg = select(1, ...)
    local loser = M.DuelWon(msg)
    if loser then return M.Shoot("duel", "beat " .. tostring(loser)) end
    local exalted = M.WentExalted(msg)                -- the standing line can come as a system line
    if exalted and msg:find(_G.FACTION_STANDING_LABEL8 or "\0", 1, true) and exalted ~= msg then
      return M.Shoot("exalted", exalted)
    end
    return nil, "not a duel win"

  elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
    local line = M.WentExalted(select(1, ...))
    if not line then return nil, "not exalted" end
    return M.Shoot("exalted", line)

  elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED"
      or event == "QUEST_REMOVED" then
    if not ns.CQ then return nil, "ignored" end
    return ns.CQ.OnEvent(event, ...)                -- class quests (Core/ClassQuest.lua)

  elseif event == "PLAYER_TARGET_CHANGED" then
    return M.LearnFace()

  elseif event == "LOOT_OPENED" then
    if not M.cargo then return nil, "not a boss's loot" end
    return nil, ("%d kept on the boss's memory"):format(M.LootWindow())

  elseif event == "PLAYER_ENTERING_WORLD" then
    if not M.claimTried then M.claimTried = true M.ClaimOld() end   -- the old notes that are this character's
    -- the stray windows: one sweep, a few seconds in (every addon loaded, its windows made); the tripwire does the rest
    if not M.sweepArmed then
      M.sweepArmed = true
      if C_Timer and C_Timer.After then C_Timer.After(M.SWEEP_AT, function() pcall(M.StraySweep) end) else pcall(M.StraySweep) end
    end
    M.SeeZone(realZone())             -- wherever you logged in or zoned to, known from now on
    M.ArmCandid()                     -- a week up? book a moment somewhere in this session
    M.HookGamba()                     -- BiS Gamba's rounds, when it is installed
    if ns.CQ then pcall(ns.CQ.Walk) end      -- the class quests you carry (Core/ClassQuest.lua)
    if M.OnThisDay then M.OnThisDay() end    -- once a day: "a year ago today..."
    return nil, "candid considered"

  elseif event == "SCREENSHOT_SUCCEEDED" or event == "SCREENSHOT_FAILED" then
    local entry = M.Log()[1]
    if entry then entry.shot = (event == "SCREENSHOT_SUCCEEDED") end
    M.Clean(false)                    -- the picture is written: the interface comes back
    if M.hdrOff then M.HdrBack() end  -- and HDR, if the shot turned it off
    if ns.Share and ns.Share.Shot then ns.Share.Shot(event) end   -- and a share card goes away
    return nil, "noted"
  end
  return nil, "ignored"
end

--- THE SNAPSHOT KEY (11 Dec 2026). Arn: "not with default print screen ... we add a bind a key to snapshot so it can
--- try and do its best on the notes and say it was a manual snapshot". A picture taken with PrintScreen has no note
--- (the album showed 472 of 2765 with one); this key takes the picture AND writes its note - where, level, group,
--- gear - as kind "manual" ("By hand"), detail "manual snapshot". Key Bindings > BiS>Keybinds (Bindings.xml), the
--- journal's SNAP key, `/bism now`. The usual gap between shots holds (a key mashed is one picture).
M.SNAP_WORD = "manual snapshot"
M.SNAP_BIND = "Memories: snapshot (with its note)"
M.SNAP_OLD = "BISMEMORIES_SNAPSHOT"     -- (its name before 1 Jan 2027; the library moves a key from it)
function M.Snapshot()
  local e, why = M.Shoot("manual", M.SNAP_WORD)
  if e then ns.Print("snapshot, with its note - %s", ns.T.text("muted", e.zone or "?"))
  else ns.Print("no snapshot (%s)", tostring(why)) end
  return e, why
end
--- The key it is bound to, as the game names it ("F11"), or nil.
function M.SnapKey()
  local k = GetBindingKey and (GetBindingKey(M.SNAP_BIND) or GetBindingKey(M.SNAP_OLD))
  return (type(k) == "string" and k ~= "") and k or nil
end
_G.BINDING_HEADER_BISMEMORIES = "BiS> Memories"
if BiSTheme and BiSTheme.Keys then BiSTheme.Keys("BiSMemories", { { key = M.SNAP_BIND, old = M.SNAP_OLD } }) end
_G.BiSMemories_Snapshot = function() M.Snapshot() end

--- "BLOCKED" NOTES (13 Nov 2026, a player on a gamepad). The client's "blocked from an action only available to the
--- Blizzard UI" names the addon, never what was going on (solved.md: breadcrumbs ARE the diagnosis). So when it names
--- us, keep when, what the client said, the last thing the camera heard, and whether a gamepad was in use - in the
--- save (`db().blocked`, newest first, M.BLOCKED_KEEP), because the player's way out is a /reload. `/bism heard`.
M.BLOCKED_KEEP = 5
function M.Blocked(kind, addon, what)
  if addon ~= ADDON then return nil end
  local d = db()
  d.blocked = type(d.blocked) == "table" and d.blocked or {}
  local top = M.recent[1]
  local note = {
    at = (time and time()) or 0,
    kind = kind == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked",
    what = type(plain(what)) == "string" and plain(what) or "?",
    after = top and (top.event .. ": " .. tostring(top.why)) or "nothing heard yet",
    pad = ns.Gamepad and ns.Gamepad() or false,
  }
  table.insert(d.blocked, 1, note)
  for i = #d.blocked, M.BLOCKED_KEEP + 1, -1 do d.blocked[i] = nil end
  return note
end

function M.Start()
  if M.frame then return M.frame end
  -- registered here, at load, and never again (an event switched from a timer is itself refused on a gamepad)
  local watch = CreateFrame("Frame")
  for _, e in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do pcall(watch.RegisterEvent, watch, e) end
  watch:SetScript("OnEvent", function(_, event, addon, what) pcall(M.Blocked, event, addon, what) end)
  M.blockWatch = watch
  local f = CreateFrame("Frame")
  for _, e in ipairs(EVENTS) do
    pcall(f.RegisterEvent, f, e)     -- ten expansions apart: an unknown event must not abort
  end
  f:SetScript("OnEvent", function(_, event, ...) M.OnEvent(event, ...) end)
  M.frame = f
  M.Log()
  pcall(M.Tripwire)                  -- the stray windows' tripwire, once, at load
  if db().hdrBack then M.HdrBack() end   -- a reload in the second a shot had HDR off: back on
  return f
end

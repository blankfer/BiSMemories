--[[
  BiSMemories :: Studio.lua - THE STUDIO'S SHOT LIST (12 Dec 2026).

  Arn: "a level 1 character that always has only our addons on and I click a button and either we do all or only the
  ones that changed" - fresh pictures for the CurseForge gallery, and Claude sees each window in the real client
  without Arn hunting the moment on his main. BiS Studio (a private addon in _bisdev/studio, never published) runs
  the list; this file only says WHAT to shoot and how to set each window up. Asked through BiSMemoriesAPI.StudioShots()
  (version 5) - the contract is _bisdev/studio/README.md.

  A STAGE IS PRETEND, AND ONLY FOR THE EYES. The journal and the lounge are shown a made-up raid night (Ragnaros, a
  death, a class quest...) by swapping what they SHOW - J.Entries, the one place both read their list from - never the
  log itself: a real memory taken mid-run is written where it always is, and nothing pretend is ever saved. Clear()
  puts J.Entries back, closes what was opened and forgets the selection. A stage proves how a window LOOKS, never that
  a real event triggers it (that still needs the real event, once).

  Each shot: { id, title, caption, files (what draws it - the PC's "did this change?" check), wait (seconds for the
  models to draw), Stage() -> the frame to crop to (or nil, why), Clear() }.
]]
local _, ns = ...
local M, J = ns.M, ns.J

local ST = {}
ns.Studio = ST

ST.WAIT = 2.5                 -- seconds a postcard needs: J.Ask looks again J.LOAD_WAIT s later, up to J.LOAD_TRIES times

local function me() return M.Me() end
local function myClass()
  if not UnitClass then return nil end
  local ok, _, token = pcall(UnitClass, "player")
  return ok and type(token) == "string" and token or nil
end

--- The pretend raid night, newest first (the order the log keeps): made fresh each time, never kept.
function ST.Night()
  local now = (time and time()) or 0
  local who, cls = me(), myClass()
  local function e(t) t.char, t.class = who, cls return t end
  return {
    e({ reason = "boss", detail = "first kill: Ragnaros", zone = "Molten Core", level = 60, at = now - 600, secs = 250,
        npc = 11502, display = 11121, role = "HEALER",
        with = { "Haden Gorefury", "Yuzu Hime", "Tzedek Heltain", "Rai Shanks", "Zoltraak Qual", "Kiiz Cristo" },
        withClass = { "WARRIOR", "WARRIOR", "PALADIN", "ROGUE", "MAGE", "WARLOCK" },
        withRole = { "TANK", "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" } }),
    e({ reason = "death", detail = "died fighting Lucifron", zone = "Molten Core", level = 60, at = now - 2400,
        killer = "Lucifron", npc = 12118, with = { "Haden Gorefury", "Tzedek Heltain" }, withClass = { "WARRIOR", "PALADIN" } }),
    e({ reason = "levelup", detail = "level 60", zone = "Burning Steppes", level = 60, at = now - 3600 * 20 }),
    e({ reason = "classquest", detail = "The Principal Source - turned in", zone = "Scholomance", level = 58,
        at = now - 3600 * 26 }),
    e({ reason = "achievement", detail = "Explore Moonglade", zone = "Moonglade", level = 58, at = now - 3600 * 30 }),
  }
end

-- show the night: what the journal and lounge list, never what is saved
local function pretend(night)
  if not ST.realEntries then ST.realEntries = J.Entries end
  J.Entries = function() return night end
end
function ST.Clear()
  if ST.realEntries then J.Entries, ST.realEntries = ST.realEntries, nil end
  if ST.realRagCam ~= nil then J.OWN_CAM[11502], ST.realRagCam = ST.realRagCam, nil end
  if ns.Lounge and ns.Lounge.Hide then pcall(ns.Lounge.Hide) end
  if J.Hide then pcall(J.Hide) end
  J.sel, J.page, J.pageNo = nil, "memories", 1
end

local function journalOn(pick)
  local night = ST.Night()
  pretend(night)
  J.page, J.pageNo = "memories", 1
  J.Show()
  J.Select(night[pick])
  return J.frame
end

ST.SHOTS = {
  { id = "journal-boss", title = "The journal: a first kill",
    caption = "The journal on a first kill: you and the boss in 3D, nameplates at your feet, who was there and how long it took.",
    files = { "Core/Journal.lua", "Core/Map.lua" }, wait = ST.WAIT,
    Stage = function() return journalOn(1) end },
  { id = "journal-death", title = "The journal: a death worth keeping",
    caption = "A death worth keeping: who killed you, standing over you.",
    files = { "Core/Journal.lua" }, wait = ST.WAIT,
    Stage = function() return journalOn(2) end },
  { id = "lounge", title = "The lounge",
    caption = "The lounge: your memories on a departure board, the window seat, the route map and the gauges.",
    files = { "Core/Lounge.lua", "Core/Journal.lua", "Core/Map.lua" }, wait = ST.WAIT + 1,
    Stage = function()
      local L = ns.Lounge
      if not (L and L.Show) then return nil, "no lounge" end
      local night = ST.Night()
      pretend(night)
      J.sel = night[1]
      if not L.Show() then return nil, "the lounge would not open (a fight?)" end
      return L.back
    end },
}

-- PROBE (12 Dec 2026, remove once picked): any camera distance lost Ragnaros (1.5 / 1.3 a speck, 0.15-0.6 gone), none
-- at all overflowed the postcard. Round 2: the camera left alone, the MODEL made smaller or moved. One picture each, for
-- Claude only (probe = never the gallery), then J.OWN_CAM[11502] takes the best.
local function scale(v) return function(m) pcall(m.SetModelScale, m, v) end end
local function back(x) return function(m) pcall(m.SetPosition, m, x, 0, 0) end end
for _, p in ipairs({ { "scale-45", scale(0.45) }, { "scale-60", scale(0.6) }, { "scale-75", scale(0.75) },
                     { "back-2", back(-2) }, { "back-5", back(-5) }, { "zoom-0", function(m) pcall(m.SetPortraitZoom, m, 0) end } }) do
  ST.SHOTS[#ST.SHOTS + 1] = { id = "probe-rag-" .. p[1], probe = true,
    title = "Probe: Ragnaros " .. p[1], caption = "Ragnaros framed: " .. p[1] .. ".",
    files = { "Core/Journal.lua", "Core/Studio.lua" }, wait = ST.WAIT,
    Stage = function()
      if ST.realRagCam == nil then ST.realRagCam = J.OWN_CAM[11502] or false end
      J.OWN_CAM[11502] = p[2]
      return journalOn(1)
    end }
end

--- The list for BiS Studio: copies of the words, the real functions (each Clear is ST.Clear).
function ST.Shots()
  local out = {}
  for _, s in ipairs(ST.SHOTS) do
    local files = {}
    for i, f in ipairs(s.files) do files[i] = f end
    out[#out + 1] = { id = s.id, title = s.title, caption = s.caption, files = files, wait = s.wait, probe = s.probe,
                      Stage = s.Stage, Clear = ST.Clear }
  end
  return out
end

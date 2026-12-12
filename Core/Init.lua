--[[
  BiSMemories :: Core/Init.lua - made by _bisdev/new-addon.sh (the house skeleton).

  What every BiS addon starts with, already wired and tested:
    * ns.T      the palette, resolved PER CALL (BiSTheme loads after us, alphabetically)
    * ns.VERSION the TOC's ## Version and nothing else's
    * ns.Print  one chat line with the addon's name in the accent colour
    * BiSMemoriesDB SavedVariables with defaults filled on ADDON_LOADED
    * the shared BiS channel (LibBiSComm): registered, booted, its off switch remembered
    * /bism (and /memories) - says hello: version, comm on/off, peers. Replace it with the real addon.
]]
local ADDON, ns = ...

local HEX = {
  ink = "ece8f6", muted = "968ead", accent = "b980ff", good = "4fd0cf", warn = "f08cb0", gold = "e5c04a",
  -- the ground colours, for the journal (0.9.0): BiSTheme's own names and values
  bg = "121020", surface = "1a1730", sunken = "221d3c", line = "2a2446", line2 = "3a3260", ink2 = "c6bedd",
}
local T = {}
ns.T = T
T.hex = HEX
function T.rgb(name)
  local real = _G.BiSTheme
  if real and real.hex and real.hex[name] and real.rgb then return real.rgb(name) end
  local hex = HEX[name] or HEX.ink
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
function T.text(name, s)
  local real = _G.BiSTheme
  if real and real.hex and real.hex[name] and real.text then return real.text(name, s) end
  return "|cff" .. (HEX[name] or HEX.ink) .. tostring(s) .. "|r"
end

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
  or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "dev"

--- THE DEPLOY STAMP (6 Nov 2026): deploy.sh writes "## X-BiS-Build: <branch>@<commit>[+] <MMDD-HHMM>" into the
--- game folder's copy of the TOC; a released zip has none. The journal shows it faint, so a test build tells
--- which copy it is. Answers nil when there is none.
function ns.ReadBuild()
  local b = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "X-BiS-Build"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "X-BiS-Build"))
  if type(b) ~= "string" or b == "" then return nil end
  return b
end
ns.BUILD = ns.ReadBuild()

function ns.Print(fmt, ...)
  local msg = select("#", ...) > 0 and fmt:format(...) or fmt
  DEFAULT_CHAT_FRAME:AddMessage(T.text("accent", ADDON) .. " " .. msg)
end

--- A GAMEPAD IN USE (13 Nov 2026, a player on CurseForge: "blocked" every so often, only with a gamepad). Then our
--- windows stay out of UISpecialFrames (Escape's list): the gamepad UI walks it from Blizzard's own code, and an
--- addon's name in it is blamed for what follows (FojjiCore skips the insert the same way, solved.md). C_GamePad.IsEnabled
--- is on both censuses; FojjiCore's C_InputInterfaceStyle is on neither.
function ns.Gamepad()
  local G = _G.C_GamePad
  if not (G and G.IsEnabled) then return false end
  local ok, on = pcall(G.IsEnabled)
  return ok and on == true
end

--- Escape closes it - unless a gamepad is in use (ns.Gamepad); the window's own X always does.
function ns.EscapeCloses(name)
  if UISpecialFrames and not ns.Gamepad() then table.insert(UISpecialFrames, name) return true end
  return false
end

ns.DEFAULTS = { comm = true }
local function db()
  BiSMemoriesDB = type(BiSMemoriesDB) == "table" and BiSMemoriesDB or {}
  for k, v in pairs(ns.DEFAULTS) do
    if BiSMemoriesDB[k] == nil then BiSMemoriesDB[k] = v end
  end
  return BiSMemoriesDB
end
ns.DB = db

-- THE SECOND COPY, because this client loses the first one. Measured on the Forever beta on
-- 19 Sep 2026: it WRITES `BiSMemoriesDB` perfectly - valid Lua, every note in it - and hands back
-- nothing at the next login. Two zone memories went that way between one save and the next, and
-- BugGrabber's session counter sat at 1 through a dozen reloads, so it is the client. The
-- per-character file is a different file in a different folder and it survives: BiSHealing proved
-- it the same afternoon (`## SavedVariablesPerCharacter`, a bind still there after a reload).
--
-- So: write both, and at login take whichever came back. They stay SEPARATE tables - two globals
-- pointing at one table is one file saved and one lost, which looks exactly like the bug.
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

local function has(t) return type(t) == "table" and next(t) ~= nil end

--- THE COPY IS ONE LINE OF TEXT (21 Oct 2026). The album page sits inside the game folder and may load a file
--- beside it as a SCRIPT - Chrome refuses it every folder picker in Program Files, but not that. A saved
--- variable that is a STRING comes out as `BiSMemoriesCharDB = "..."`, which is a line of JavaScript as much
--- as of Lua; a table would come out as Lua alone and stop the page. So the copy is the whole table written
--- as Lua text on one line, read back here with loadstring (in an empty environment: data, never code), and
--- by the page with the same reader it uses for the account file. No newline ever goes in it.
local ESC = { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function ser(v, out)
  local t = type(v)
  if t == "string" then
    out[#out + 1] = '"' .. (v:gsub('[%c\\"]', function(c) return ESC[c] or "" end)) .. '"'
  elseif t == "number" then
    out[#out + 1] = (v == math.floor(v) and v < 1e15 and v > -1e15) and string.format("%d", v) or string.format("%.17g", v)
  elseif t == "boolean" then
    out[#out + 1] = v and "true" or "false"
  elseif t == "table" then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      local kt, xt = type(k), type(x)
      if (kt == "string" or kt == "number") and (xt == "string" or xt == "number" or xt == "boolean" or xt == "table") then
        out[#out + 1] = "["
        ser(k, out)
        out[#out + 1] = "]="
        ser(x, out)
        out[#out + 1] = ","
      end
    end
    out[#out + 1] = "}"
  else
    out[#out + 1] = "nil"
  end
end
function ns.Serialize(v)
  local out = {}
  ser(v, out)
  return table.concat(out)
end
function ns.Deserialize(s)
  if type(s) ~= "string" or s == "" or not loadstring then return nil end
  local fn = loadstring("return " .. s)
  if not fn then return nil end
  if setfenv then setfenv(fn, {}) end
  local ok, v = pcall(fn)
  return ok and type(v) == "table" and v or nil
end

--- On the way out: everything, since this addon's table is small and all of it matters.
function ns.MirrorOut()
  if type(BiSMemoriesDB) ~= "table" then return end
  BiSMemoriesCharDB = ns.Serialize(BiSMemoriesDB)
end

--- At login: only when the account-wide table came back without a log and the per-character one
--- has one. A client that keeps both never reaches this.
function ns.MirrorIn()
  local acct, char = BiSMemoriesDB, BiSMemoriesCharDB
  if type(char) == "string" then char = ns.Deserialize(char) end      -- since 21 Oct: one line of text
  -- WHERE YOU HAVE BEEN COMES HOME EITHER WAY. The rescue below is gated on the LOG - fair enough,
  -- the log is what a player would miss - and `zones` only ever came back as a passenger on it. A
  -- character who has not taken a photograph yet has no log to ride on, so their map was forgotten
  -- at every login and every place they knew was "new" again (Arn, 24 Sep: "too many screenshots
  -- of places that i have already been at"). The two lists are merged on their own, first, and
  -- merged rather than replaced: neither copy is more right about a place than the other.
  -- (only before 0.9.0's per-character books: after them, an old mirror's shared list must not come back
  -- and be handed out a second time - Memories.lua M.Inherit)
  if type(char) == "table" and type(char.zones) == "table" and not (type(acct) == "table" and type(acct.chars) == "table") then
    BiSMemoriesDB = type(acct) == "table" and acct or {}
    acct = BiSMemoriesDB
    acct.zones = type(acct.zones) == "table" and acct.zones or {}
    for name in pairs(char.zones) do acct.zones[name] = true end
  end
  if has(acct) and has(acct.log) then return false end
  if not (has(char) and has(char.log)) then return false end
  BiSMemoriesDB = type(acct) == "table" and acct or {}
  for k, v in pairs(char) do BiSMemoriesDB[k] = copy(v) end
  return true
end

--- FOREVER 1.0 (Arn, 7 Nov 2026: "everything shouldn't start off per se ... the core functionality when you install
--- this add-on is you expected to take some screenshots"; and "everybody that already has the addons installed, I
--- don't wanna change default settings that they have on"). ns.DEFAULTS now carries what a NEW install starts with -
--- the big moments on, the extras off. An EXISTING save gets, once, every one of those extras it has no value for,
--- at the value 0.10.1 would have filled in (ns.WAS, Memories.lua) - so nothing it had changes. `acct`/`char` are the
--- two saved tables AS THE CLIENT HANDED THEM BACK, before the rescue and the defaults: either one with anything in
--- it is a player who had the addon (Forever once handed back no account-wide file at all - the per-character copy
--- is the witness). Runs after MirrorIn, before db(). Answers "new", "frozen" or nil (already stamped).
function ns.Forever10(acct, char)
  if type(char) == "string" then char = ns.Deserialize(char) end
  local existing = has(acct) or has(char)
  BiSMemoriesDB = type(BiSMemoriesDB) == "table" and BiSMemoriesDB or {}
  local d = BiSMemoriesDB
  if d.forever10 then return nil end
  d.forever10 = true
  if not existing then return "new" end          -- db() writes the quiet defaults in a moment
  for k, v in pairs(ns.WAS or {}) do
    if d[k] == nil then d[k] = v end
  end
  return "frozen"
end

--- A SETTING ADDED AFTER 1.0 IS WRITTEN, NEVER READ OFF NIL (8 Nov 2026, the share card's `shareHidden` first). Each
--- `ns.ADDED` row = { stamp = "name", values = { key = value } }: once per save - a new install AND an existing one -
--- every value the save has nothing for is written in, and the stamp set, so a player's own choice later is never
--- overwritten. Runs after ns.Forever10, before db(). Answers how many rows it wrote.
ns.ADDED = {}
function ns.WriteAdded()
  BiSMemoriesDB = type(BiSMemoriesDB) == "table" and BiSMemoriesDB or {}
  local d, n = BiSMemoriesDB, 0
  for _, a in ipairs(ns.ADDED) do
    if not d[a.stamp] then
      for k, v in pairs(a.values) do
        if d[k] == nil then d[k] = v end
      end
      d[a.stamp] = true
      n = n + 1
    end
  end
  return n
end

--- MORE NOTES (11 Dec 2026). Arn: "why do we have a limit on notes wont they fill up when they have a lot of
--- characters?" They do: the log is ONE notebook for every character on the account, and his main's filled its 250 in
--- five weeks, pushing old captions out (the pictures stay; their words went). The limit exists because the client
--- reads the whole save at every login and writes it at every /reload and logout, ~1 KB a note. 1000 now (~1 MB).
--- A save still on the old 250 gets 1000, once (stamp keep1000); any other number was a player's own and stays.
ns.KEEP_WAS, ns.KEEP = 250, 1000
function ns.KeepMore()
  local d = BiSMemoriesDB
  if type(d) ~= "table" or d.keep1000 then return false end
  if d.keep == nil or d.keep == ns.KEEP_WAS then d.keep = ns.KEEP end
  d.keep1000 = true
  return true
end

-- the shared BiS channel: no setting of this addon may gate it; only /biscomm off does,
-- and that choice survives a logout here
ns.Comm = {}
function ns.Comm.Boot()
  local lib = _G.LibBiSComm
  if not lib then return end
  lib:RegisterAddon(ADDON, ns.VERSION)
  if db().comm == false then lib:SetEnabled(false) end
  if db().commShare == false and lib.SetSharing then lib:SetSharing(false) end   -- /biscomm share off (minor 12)
  lib:Boot()
  if lib.LootStore then  -- minor 21: the raid loot recorder keeps its book here (any one BiS addon is enough)
    db().lootBook = db().lootBook or {}
    lib:LootStore(db().lootBook)
  end
end
function ns.Comm.Save()
  local lib = _G.LibBiSComm
  if lib then db().comm = lib:Enabled() end
  if lib and lib.Sharing then db().commShare = lib:Sharing() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == ADDON then
    -- WHICH COPY CAME BACK (0.9.0, `/bism db`): the stamp each file was saved with, read before anything
    -- touches them. Two answers tell "the client never read it" from "our write never landed" - and
    -- once the account-wide one comes back on Forever every time, the second copy can go.
    ns.dbSeen = {
      acct = type(BiSMemoriesDB) == "table" and BiSMemoriesDB.stamp or nil,
      char = (type(BiSMemoriesCharDB) == "table" and BiSMemoriesCharDB.stamp)
             or (type(BiSMemoriesCharDB) == "string" and tonumber(BiSMemoriesCharDB:match('%["stamp"%]=(%d+)'))) or nil,
    }
    local acct0, char0 = BiSMemoriesDB, BiSMemoriesCharDB   -- as the client handed them back
    ns.rescued = ns.MirrorIn()                       -- before db(), so the log is there to find
    ns.firstRun = ns.Forever10(acct0, char0)         -- before db() too: a new install, or an old save frozen
    ns.WriteAdded()                                  -- the settings added since 1.0, written in once
    ns.KeepMore()                                    -- 250 notes -> 1000, once (11 Dec 2026)
    db()
    ns.Comm.Boot()
    if ns.M and ns.M.Start then ns.M.Start() end     -- the camera, once the DB exists
  elseif event == "PLAYER_LOGOUT" then
    ns.Comm.Save()
    db().stamp = time and time() or 0                -- read back at the next login (`/bism db`)
    ns.MirrorOut()                                   -- the copy this client will actually give back
  end
end)

-- /bism FIRST (Arn, 12 Oct 2026: "we rename all the old ones to keep it consistent") - the family's
-- /bis* commands: /bish, /bist, /bisg, /bism. /memories stays as an alias so no macro or habit breaks.
SLASH_BISMEMORIES1 = "/bism"
SLASH_BISMEMORIES2 = "/memories"
SlashCmdList.BISMEMORIES = function(input)
  -- Core/Slash.lua loads after this file and owns the real commands; if it ever fails to load,
  -- the addon still answers rather than throwing a nil call at whoever typed it.
  if ns.Slash then return ns.Slash(input) end
  ns.Print("loaded, but the commands did not - version %s", ns.VERSION)
end

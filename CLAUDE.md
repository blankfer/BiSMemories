Read ../_bisdev/CLAUDE.md first.

## Layout (BiSMemories only)

- `BiSMemories.toc`: the load order and the only place the version lives (`## Version`). It also carries
  `## X-Curse-Project-ID` (0 until the CurseForge project exists) and `## X-CurseForge-GameVersionType`,
  which `dev/release.ps1` reads.
- `Core/Init.lua`: the house skeleton from `_bisdev/new-addon.sh` — palette per call (`ns.T`), `ns.VERSION`
  from the TOC, `ns.Print`, `BiSMemoriesDB` defaults, the shared BiS channel booted with its off switch saved,
  and `/bism` (alias `/memories`, the old name, since 12 Oct 2026) - the real commands live in `Core/Slash.lua`.
- `Core/Memories.lua`: the camera - triggers (`M.TRIGGERS`, plain words `M.Word`), `M.Shoot` (each note
  carries the character, class/race, map spot `M.Spot`, gear ids `M.Gear`, the stage directions `M.Stage` (23 Dec 2026: facing, who you dealt
  with, the group's races and places - for a replay that is not built yet; API 6), and extras: npc, killer, secs),
  clean shots (`M.Clean`: UIParent FADED - SetUIVisibility is protected; plus the STRAY windows that ignore their parent's
  alpha - `M.strays`, found by one login sweep `M.StraySweep` and a tripwire `M.Tripwire` on each widget type's shared
  SetIgnoreParentAlpha, faded by `M.StraysOut` / back by `M.StraysBack`; `/bism probe stray`), HDR-safe shots (27 Nov,
  emilien-puget's report rebuilt: `M.Shutter` = `M.HdrOff` HDROutput 0 + `M.HDR_SETTLE` wait + the shot, `M.HdrBack` on
  SCREENSHOT_* or `M.HDR_BACK`; `db.hdrBack` survives a reload; `hdrShot`, `/bism hdr`), per-character books `M.Char()` = `d.chars["Name-Realm"]`
  {zones, bosses, firsts, gambaBest, owner} (the pre-0.9.0 shared `d.zones` goes once to the main, `M.Inherit`).
  NO REALM on Forever since 21 Nov 2026 (1.60.1 LU2: GetRealmName ""): `M.KeyFor` keeps the character's ONE existing
  "Name-<realm>" key (a book or a note; a book's `owner` = whole name from `M.Whole`, never taken by another whole
  name), else "Name-" (new, or two realms = no guess); `M.FoldStray` folds the bug's "Name-?" (and a "Name-") in
  once via `M.MergeBook` (union, earliest firsts, kills add, best lowest, gamba highest), notes re-owned, the stray
  books kept in `d.keptBeforeRealmFix`. The suite's GetRealmName answers "" (top of dev/tests.lua),
  bosses = first kill + fastest yet (`M.BossKill`, ENCOUNTER_START timing), deaths worth keeping
  (`M.Death`: C_DeathRecap killer, BiSToolsAPI.IsRival, the first death per boss `M.FirstBossDeath` - "death:<boss>" in firsts, old log notes count, first death), firsts (mount,
  riding), the biggest BiS Gamba win (BiSGambaAPI callback). `M.OnEvent` scrubs secrets, then `M.Decide`.
- `Core/ClassQuest.lua` (`ns.CQ`, 11 Dec 2026; Arn's shaman class quest in Scholomance got no picture - research in
  `C:\Users\arnol\BiS\reports\Forever class quest memories.md`): trigger `classquest` (on for every save, `ns.ADDED`
  stamp `classq1`). Two pictures per class quest WITH WORK IN IT (`CQ.HasWork`: objectives): THE MOMENT (`CQ.Check` on
  QUEST_LOG_UPDATE - a carried quest turning complete; the log reads plainly inside, in a fight too) and THE TURN-IN
  (`CQ.TurnedIn` on QUEST_TURNED_IN - only when the moment was shot, or a big one in `CQ.KNOWN`). Class = tag 21 /
  tagName "Class" (`CQ.IsClass`, UNVERIFIED Forever sets it), else the log header is your class's name, else `CQ.KNOWN`.
  The book `M.Char().classq` (title, how, work, done, shot, goneAt) is walked (`CQ.Walk`) only on QUEST_ACCEPTED /
  QUEST_REMOVED / PLAYER_ENTERING_WORLD; with nothing carried a log update asks the client nothing. Never by a
  creature's name or yell (secret inside). Events appended to `M.EVENTS` at load (registered once, never from a timer).
  ATTUNEMENTS AND KEYS ride the same book and events (11 Dec 2026): `CQ.ATTUNE` (id -> the place it opens; Onyxia
  6502/6602, Core 7848, BWL 7761, Seal 4742/4743, Scholomance key 5505/5511, Shadowforge 3802, Celebras 7046 - ids from
  ForeverDungeonJournal 3.0.7's data, BETA), `how = "attune"`, trigger `attune` (stamp `attune1`), `CQ.KindOf` picks the
  kind and the fallback name ("Molten Core attunement").
- `Core/Moments.lua`: on this day (`M.OnThisDay`, once a day), the year (`M.Summary`, `M.SummaryLines`),
  the group photo (`M.GroupPhoto` / `M.Countdown`, LibBiSComm MOD "MEM" CMD "SNAP").
- `Core/Map.lua` (`ns.MapView`): the journal's map page as a NAVIGATION DISPLAY (8 Nov 2026) - map art tiles
  (kept per map, `MV.pieces`) + `C_Map.GetMapRectOnMap` (BiS Guild's Where.lua way) on a canvas inside a
  ScrollFrame that cuts at the glass; a view per panel `{ z, cx, cy }` (`MV.ZOOMS` 1-16x, `MV.Zoom` around the
  cursor, `MV.ZoomOn`, drag = an OnUpdate only while the button is down, `MV.StopDrag`); pins are HOLLOW squares
  (four sides + a dark outline, no fill), merged within `MV.MERGE` px into one box with a count (`MV.Clusters`).
  `Core/Pins.lua` (`ns.Pins`): world-map pins via HereBeDragons-Pins (the corner-bracket viewfinder).
- `Core/Journal.lua` (`ns.J`): the GLASS COCKPIT (8 Nov 2026), 1001 x 700 (1.43:1, `J.Fit` scales it down on a
  short screen, clamped): BiSTheme housing, two black displays (`f.left`, `f.right`), the display colours in
  `J.GLASS` / `J.Glass` / `J.Ink` (green ok, cyan labels, magenta chosen, amber caution, white data). Bezel keys
  (`J.Key`: raised, pops, green `lit` bar) - `f.tabs` MEMORIES / MAP / YEAR, `f.who` CHARACTER, `f.close`, soft
  keys `f.prev`/`f.next` (memories) or `f.rangeDown`/`f.knob`/`f.rangeUp` (map). Left: `J.Pages()` (`J.PER` = 6
  memories a page, night headings repeated), `J.Turn`, `J.PageOf`, magenta brackets `f.selL/R`; or the map
  (`J.PaintMap`) or the year. Right: the postcard (`J.Postcard`, poses `J.POSES` - a few a kind, one kept per memory by its time `J.PoseFor`,
  a click on yourself walks on `J.PoseClick` (never on the share card); a killer gloats `J.GLOAT` if its model has the
  move; `J.POSE` = each kind's old one pose; the creature by `display`,
  BiS Tools' `CodexCreature`, else `npc` - `J.Ask` looks again `J.LOAD_WAIT` later, asks again if nothing drew,
  `J.Look` sets the pose (a boss `J.DEAD`, UNVERIFIED, else 1) and the camera only once drawn), the note, the data
  blocks `f.data` (`J.DATA`). THE NAMEPLATES (12 Dec 2026, Arn picked B): `J.Plates` (journal postcard only, never the share card or
  lounge) - a name + bar over each model from `J.PlateFor`: boss kills and deaths only; the one who fell an empty red bar
  "0% - DEFEATED / FALLEN" + the raid skull (`J.SKULL`), the other a dim outline "STANDING / WON" (health is secret on
  Forever: never drawn full); yours, standing, is FILLED in your class colour (who you are, Arn 12 Dec), the word dark or white by how light it is;
  after a boss kill it says a JOKE BRAG (`J.BRAG`, one a memory by its time `J.BragFor`: "100% - OWNED", "ONE SHOT -
  75%"...), filled to that made-up number - never your health. The memo line (ALBUM, `f.pathBox`, the count), the on-this-day card (`J.Toast`),
  the countdown (`J.Count`).
- `Core/Lounge.lua` (`ns.Lounge`, `L`): THE CLIPPER LOUNGE (8 Nov 2026), the journal full screen (`/bism lounge`, lng,
  clipper; the journal's `f.lounge` key). `BiSMemoriesLounge` = a dark backdrop on UIParent (FULLSCREEN_DIALOG, Escape)
  holding `L.room`, drawn at ONE design size `L.W` x `L.H` (16:9; every place in units `L.U` = 1% of the width, the
  mockup's cqw) and `SetScale`d to the largest 16:9 that fits UIParent each time it opens (`L.Size`); `L.Fonts` keeps
  every word at its share of the width, never under `L.MIN_FONT` (9) on the screen. Parts (`L.parts`): the departure
  board `L.board` (`L.ROWS` flights a page, `L.TILES` split-flap tiles per column, `L.Flights` codes BOS/LVL/PLC...,
  `L.Remark`; `L.Flip` = an OnUpdate only while the letters clatter, `L.FLIP_BUDGET`); the window seat `L.seat` (sky
  bands, the shade, `L.post` = J.Postcard's holder - J.Postcard(e, p) draws into any `{you, them, note}`; clips its
  children) under OUR OWN surround art `L.surround` (Media/window.tga, made by `dev/art.py` - also disc.tga, ring.tga);
  the boarding pass `L.Pass(parent, fonts)` (a frame of its own, words from `L.PassFields(e, list, {private})` - one
  place, for the coming SHARE card; branded BiS> Memories, never "Clipper", Arn 8 Nov); the note card (`L.CardFields`),
  the sign, the call pills (`L.call`); the paper route map `L.map` (Map.lua's MV with `panel.paper` / `panel.pal`, dashed
  arcs `L.Arcs` in time order, Lines); the gauges `L.gauges` (`L.Counts`, `L.Angle`, needles = Lines, `L.Swing` once
  on opening). The chosen memory is the journal's `J.sel`. Shut (Escape, X, `PLAYER_REGEN_DISABLED`): OnHide stops
  the flip, the swing and a drag; it does not open in a fight (`L.InFight`). Its SHARE pill (`L.call.share`, in
  `L.shareRow` beside the sign) and its hands for Share.lua: `L.Px`, `L.At`, `L.Fill`, `L.Word`, `L.Box`, `L.Width`.
- `Core/Share.lua` (`ns.Share`, `S`): THE SHARE CARD (8 Nov 2026) - `/bism share [n]` (shr), the journal's `f.share` key,
  the lounge's pill, `S.Take(e)`. `BiSMemoriesShare` = a frame with NO parent (the clean shot fades UIParent, never it),
  pinned over UIParent at its scale, FULLSCREEN_DIALOG, Escape; the lounge's teal + walnut trim, `S.room` at the lounge's
  design size `SetScale`d to the largest 16:9 (`S.Size`), the ticket `S.ticket` at `S.TICKET` (the mockup's 7/12 inset):
  the seat column (`S.window` clips, sky bands, `S.post` = J.Postcard's holder with `post.own`, under our `S.oval` art -
  Media/oval.tga, dev/art.py), the middle (`S.f`: brand, head, title shrunk to fit `S.TITLE_EM`, the tangerine line
  `S.Line`, route, `S.FIELDS`, CREW, CARGO), the stub (kind, `S.bars`, place, the BiS> MEMORIES stamp). Words from
  `S.Fields(e, list, hide)` (L.PassFields underneath; hidden = class only, "4 friends: ..." in `S.CLASS_INK`; cargo names
  `S.Item`, `S.QUALITY_INK`). Up: the journal / lounge step out (`S.was`), `S.Wait` every `S.STEP` until `S.Ready` (the
  models drawn, `them.lookedFor` from J.Look) or `S.WAIT_MAX`, `S.Capture` = M.Clean(true) + one Screenshot + the note
  (reason "share", `crop` = `S.Rect()` fractions, `of`, `hidden`) via `M.Keep`; down on SCREENSHOT_* (`S.Shot`) or
  `S.BACK` s, OnHide gives the interface back and reopens what stepped out. A fight: refused / closed at once.
  `shareHidden` (default hidden) is written into every save once by `ns.ADDED` (Init.lua `ns.WriteAdded`, stamp
  `share1`). Share notes are kept in the log but are not memories: `J.Entries`, the year and on-this-day skip them.
  API `ShareCard` / `ShareMemory` (version 4) through `S.Card` / `S.Take`.
- Cargo (Memories.lua, 8 Nov 2026): a boss memory keeps item links seen in the `M.CARGO_FOR` s after it (`M.WatchCargo`,
  a timer ends it; `M.AddCargo` from CHAT_MSG_LOOT, `M.LootWindow` on LOOT_OPENED), `M.CARGO_MAX` at most.
- `Album/BiSMemories-Album.html`: the NIGHT FLIGHT look (8 Nov 2026, the family style: a night drive in a luxury cockpit) - the header
  is a windscreen (`.sky`: sunset, striped sun, `.city` skyline path, the rolling `.floor` grid, `.pillar`s) over a leather `.dash`
  and a walnut `.trim`; pictures are glass displays in a bezel, the search is a green scratchpad, counts are keys (magenta when
  chosen); colours are the journal's J.GLASS, system fonts only (offline). A "share" note with a crop (`cropOf`) is drawn as its ticket cut out with a canvas
  (`shareFigure`, `cutInto`), SAVE IMAGE (`saveCard`, toDataURL + download) and COPY (`copyCard`, ClipboardItem, shown
  only where it exists); a picture opened by relative path cannot be handed over (canvas taint) - `pickCard` asks for it.
  EVERY ACCOUNT (11 Dec 2026): Forever gives two account folders; `readNotesFiles` / `mergeNotes` / `copiesNewestFirst`
  join every account's notes, so alts show and the WHOSE picker (`people`) appears. MISSING CAPTIONS (11 Dec 2026):
  every character's copy is read too, newest first after the account files (`copyText` unwraps one) - an old copy holds
  notes the account's file has let go; and a picture with no note takes one named 1-3 s before it (`noteFor`,
  `stemAt`: the client writes the file a second after `shotStem` named it). The log holds `keep` = 1000 since (was
  250; `ns.KeepMore`, stamp `keep1000`). PrintScreen pictures have no note; THE SNAPSHOT KEY does (`M.Snapshot`, kind
  manual, detail "manual snapshot"; `Bindings.xml` in BiS>Keybinds; the journal's `f.snap` key; `M.SnapKey`). THE SHARE PICTURE (11 Dec 2026, Arn
  picked looks A + C of three sketches): the lightbox's SHARE opens `#sharebox` - the whole screenshot, never cut, at a
  feed size (`SHARE_SIZES` 4:5 / 1:1 / 16:9 / 9:16), its bands the card (`SHARE_DRAW.pass` boarding pass, `.clean` the
  picture blurred behind white type); `sharePlace` shrinks a 16:9 shot so the card keeps `need`; `shareWords` (names
  hidden unless ticked), `shareText` (shrinks to 60% / 12 px, then "..."). Look + size kept in localStorage. A pick (the
  canvas-taint rule) first puts the picture's whole path on the clipboard (`clipPath` / `shotPath`: Ctrl+V, Enter in
  the file window), then draws on a fresh canvas (`freshCanvas` - a canvas once marked stays marked; Arn found it live).
  WRAP + SHOW + GUILD (12 Dec 2026): words wrap at spaces (`shareWrap` / `shareFit` - biggest size down to 60% / 12 px
  that fits `max` wide, `lines` lines and `room` tall; `sharePut` draws a block from its top, `SHARE_LEAD`), "..." only
  past that; the group is a block of its own (clean) or a row (tall pass) / cell (wide pass). `SHARE_SHOW` (guild,
  level, date, group) kept in `sharePick.show`. Notes keep `guild` (`M.Guild`), `role` and `withRole` (`M.Role`: the
  role the group set, else a raid's MAINTANK; never guessed from the class) since 12 Dec.
  WHO WAS THERE BY ROLE (12 Dec 2026, Arn picked B of three crew sketches - "it shows full names"): the album reads
  `class`, `role`, `withClass`, `withRole` (`listOf`, false kept place for place); `shareWords` gives `team` (you first);
  `shareTeam` draws rows TANK / HEAL / DPS / GROUP (`shareTeamRows`; a note with no roles = one row in class order), each
  person a class-coloured tag (`SHARE_CLASS`: WAR/PRI...; Blizzard's icons are not ours) + the name in class colour (ink
  on paper); shrinks to 60% / 17 px, then the fewest dropped for "+N more" (`shareTeamLay`). The clean look gives the
  team its room first (`shareTeamNeed`); the wide pass gives it a column, the tall pass a taller ticket for a raid.
  `dev/album-test.js` (node, by hand) lays out 72 cards and keeps every word on the card, off the picture, apart.
- `Core/Studio.lua` (`ns.Studio`, 12 Dec 2026): THE STUDIO'S SHOT LIST for BiS Studio (private addon in
  `_bisdev/studio`, contract in its README) through `BiSMemoriesAPI.StudioShots()` (API version 5): `journal-boss`,
  `journal-death`, `lounge`. A stage shows a pretend raid night (`ST.Night`) by swapping `J.Entries` - never the log, so
  a real memory mid-run is kept; `ST.Clear` puts it back, shuts the windows, forgets the pick.
- `UI/Options.lua` (`ns.CFG`): BiSTheme's options window in two columns, the minimap button (kit standard, Minimap
  minor 5: left = journal, right = `CFG.Toggle`, our own options window - right-click again closes it, never the
  game's options) and the BiS> Memories page in the game's options (`CFG.RegisterPage`, at PLAYER_LOGIN). Since 8 Nov
  2026 the page is the kit's dashboard (`T.Dashboard`, Settings minor 3, the family rule): `CFG.Pages()` regroups the
  window's own rows (`CFG.Sections()` makes the tables ONCE, so both hold the same ones) into eleven sections - the
  camera, milestones, bosses*, loot*, deaths*, out in the world, group photos*, the journal, world-map pins*, the
  album page, share cards (* = a switch of its own, through the row's setter = what `/bism on|off` / `/bism pins` write).
  `CFG.Model()` repaints our window when it is open. The window is never held inside the page; its buttons (journal,
  a picture now, group call) put the game's options away first.
- Forever 1.0 (7 Nov 2026): `ns.DEFAULTS` = what a NEW install gets (big moments on, extras off); `ns.WAS`
  (Memories.lua) = 0.10.1's values, written once into an EXISTING save by `ns.Forever10` (Init.lua, before `db()`;
  stamp `forever10`). A per-character mirror alone counts as existing. A setting added AFTER 1.0 goes in `ns.ADDED`
  ({ stamp, values }) and is written into every save, new and existing, once (`ns.WriteAdded`, right after Forever10).
- `Libs/BiSKit/`: THE ONE LIBRARY (25 Dec 2026), parts look, minimap, talk; written by `../BiSTheme/dev/kit.py put BiSMemories`,
  never by hand. The phone is BiS>OS's, not in here. Since 0.9.0 also in `Libs/`: `LibStub`, `CallbackHandler-1.0`, `HereBeDragons` (BSD), BiS
  Tools' copies byte for byte - `Libs/THIRD-PARTY.txt`. The suites compile HereBeDragons, never run it.
- `dev/tests.lua`: headless suite on `dev/kit.lua` (Nebbinator's strict harness, verbatim). Loads the TOC's
  files in order, fails on any global not in `ALLOWED`. `dev/theme.lua`: the palette law.
- `dev/release.ps1`: zip + CurseForge upload (normally GitHub runs it on a tag — see
  `../_bisdev/docs/playbook.md`).
- `.github/workflows/check.yml` (every push/PR) and `release.yml` (tag = release, PR = dry run).

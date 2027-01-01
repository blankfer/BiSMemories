// The album page's note-reading, run by hand: node dev/album-test.js Album/BiSMemories-Album.html ["<game>/WTF/Account"]
// (11 Dec 2026: every account's notes joined, so alts on a second account folder get their captions)
const fs = require("fs"), vm = require("vm");
const html = fs.readFileSync(process.argv[2], "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
scripts.forEach((s, i) => { try { new vm.Script(s); } catch (e) { console.log("SYNTAX script", i, e.message); process.exit(1); } });
const all = scripts.join("\n");
function grab(name) {
  const at = all.indexOf("function " + name + "(");
  if (at < 0) throw new Error("no " + name);
  const end = all.indexOf("\n}", at);
  return all.slice(at, end + 2);
}
const names = ["readNotes", "entryAround", "withOf", "listOf", "cropOf", "accountOf", "mergeNotes", "copiesNewestFirst", "kindOf"];
const ctx = { IMAGE: /\.(jpe?g|png|tga)$/i };
vm.createContext(ctx);
vm.runInContext(names.map(grab).join("\n"), ctx);
let pass = 0, fail = 0;
const ok = (c, m) => { if (c) pass++; else { fail++; console.log("FAIL", m); } };
ok(ctx.accountOf("_forever_/WTF/Account/123456#1/91/Alt-Realm/SavedVariables/BiSMemories.lua") === "123456#1", "account of a copy");
ok(ctx.accountOf("WTF\\Account\\MYACCOUNT\\SavedVariables\\BiSMemories.lua") === "MYACCOUNT", "account, backslashes");
ok(ctx.accountOf("x.lua") === "", "no account");
const m = ctx.mergeNotes([{ a: 1, b: "new" }, { b: "old", c: 3 }]);
ok(m.a === 1 && m.b === "new" && m.c === 3, "merge: union, the newer wins");
const n = ctx.copiesNewestFirst([
  { path: "WTF/Account/A/91/x/SavedVariables/BiSMemories.lua", text: '["stamp"]=100' },
  { path: "WTF/Account/A/91/y/SavedVariables/BiSMemories.lua", text: '["stamp"]=300' },
  { path: "WTF/Account/B/91/z/SavedVariables/BiSMemories.lua", text: '["stamp"]=200' }]);
ok(n.length === 3 && n[0].at === 300 && n[1].at === 200 && n[2].at === 100 && n[0].account === "A", "every copy, newest first");

// ONE SECOND LATE + OLD COPIES (Arn, 11 Dec 2026: "some memories dont have notes")
const lctx = {};
vm.createContext(lctx);
vm.runInContext("var notes = {};" + ["stamp", "pad2", "stemAt", "noteFor", "stemsOf", "copyText"].map(grab).join("\n"), lctx);
ok(lctx.stemAt(lctx.stamp("WoWScrnShot_123126_235959")) === "WoWScrnShot_123126_235959", "stemAt is stamp backwards");
vm.runInContext('notes = { WoWScrnShot_121126_204258: { reason: "boss" }, WoWScrnShot_121126_100000: { reason: "levelup" }, WoWScrnShot_121126_120000: { reason: "own" } };', lctx);
ok(lctx.noteFor("WoWScrnShot_121126_204259", {}).reason === "boss", "a picture one second late takes its note");
ok(lctx.noteFor("WoWScrnShot_121126_100003", {}).reason === "levelup", "three seconds late too");
ok(lctx.noteFor("WoWScrnShot_121126_100004", {}) === null, "four is too far");
ok(lctx.noteFor("WoWScrnShot_121126_100001", { WoWScrnShot_121126_100000: true }) === null, "never a note whose own picture is there");
ok(lctx.noteFor("WoWScrnShot_121126_120000", {}).reason === "own", "its own note first");
ok(lctx.noteFor("WoWScrnShot_121126_120001", {}).reason === "own" && lctx.noteFor("x.jpg", {}) === null, "and a name with no time has none");
ok(lctx.noteFor("WoWScrnShot_010127_000000", {}) === null, "a new year's first second asks last year's last ones, finds none");
ok(lctx.copyText('BiSMemoriesCharDB = "{[\\"log\\"]={[1]={[\\"file\\"]=\\"WoWScrnShot_x\\"}}}"\n') === '{["log"]={[1]={["file"]="WoWScrnShot_x"}}}', "a character's copy unwrapped");
ok(lctx.copyText("") === "", "an empty copy is empty");
// the real saves, on a machine that has them (argv[3] = a game's WTF/Account folder; skipped without it)
const W = process.argv[3];
if (W && fs.existsSync(W)) {
  const each = fs.readdirSync(W).map(a => W + "/" + a + "/SavedVariables/BiSMemories.lua")
    .filter(p => fs.existsSync(p)).map(p => ctx.readNotes(fs.readFileSync(p, "utf8")));
  const joined = ctx.mergeNotes(each);
  each.forEach((n, i) => console.log("account " + (i + 1) + ":", Object.keys(n).length, "notes,",
    new Set(Object.values(n).map(x => x.char)).size, "characters"));
  console.log("joined:", Object.keys(joined).length, "notes,", new Set(Object.values(joined).map(x => x.char)).size, "characters");
  ok(Object.keys(joined).length === new Set(each.flatMap(n => Object.keys(n))).size, "joined = every picture of every account");
  // the old character copies hold captions the account files let go (the 250 cap); one second late finds the rest
  const copies = [];
  fs.readdirSync(W).forEach(a => { const r = W + "/" + a + "/91"; if (fs.existsSync(r)) fs.readdirSync(r).forEach(c => {
    const q = r + "/" + c + "/SavedVariables/BiSMemories.lua"; if (fs.existsSync(q)) copies.push({ mtime: fs.statSync(q).mtimeMs, text: fs.readFileSync(q, "utf8") }); }); });
  copies.sort((x, y) => y.mtime - x.mtime);
  const full = ctx.mergeNotes(each.concat(copies.map(c => ctx.readNotes(lctx.copyText(c.text)))));
  const shots = fs.existsSync(W + "/../../Screenshots") ? fs.readdirSync(W + "/../../Screenshots").filter(f => ctx.IMAGE.test(f)) : [];
  if (shots.length) {
    vm.runInContext("notes = " + JSON.stringify(full) + ";", lctx);
    const have = lctx.stemsOf(shots), stems = shots.map(f => f.replace(/\.[a-z]+$/i, ""));
    const before = stems.filter(s => joined[s]).length, after = stems.filter(s => lctx.noteFor(s, have)).length;
    const orphan = Object.keys(full).filter(k => !have[k] && !stems.some(s => lctx.noteFor(s, have) === full[k]));
    console.log("pictures:", shots.length, "| with a note before:", before, "| now:", after, "| notes with no picture:", orphan.length);
    ok(after > before, "the old copies and one-second-late notes caption more pictures");
  }
}
// readNotesFiles: every file read, joined, captions on the pictures already loaded
const rctx = { shots: [{ name: "a.jpg" }, { name: "z.jpg" }], keptFrom: null, remembered: null, rendered: 0,
  readNotes: t => ctx.readNotes(t), mergeNotes: l => ctx.mergeNotes(l),
  remember: n => { rctx.remembered = n; }, render: () => { rctx.rendered++; },
  FileReader: function () { const r = this; r.readAsText = f => { r.result = f.text; r.onload(); }; } };
vm.createContext(rctx);
vm.runInContext("var notes; " + ["readNotesFiles", "stamp", "pad2", "stemAt", "noteFor", "stemsOf", "copyText"].map(grab).join("\n"), rctx);
let called = 0;
rctx.readNotesFiles([{ text: '{ ["file"] = "a.jpg", ["char"] = "Main-", }' }, { text: '{ ["file"] = "z.jpg", ["char"] = "Alt-", }' }], () => { called++; });
ok(called === 1, "readNotesFiles: then, once");
ok(rctx.shots[0].note && rctx.shots[0].note.char === "Main-" && rctx.shots[1].note && rctx.shots[1].note.char === "Alt-",
   "both accounts' captions on the pictures");
ok(rctx.remembered && rctx.remembered["z"] && rctx.keptFrom === "folder", "and kept for next time");
// a character's copy fills a caption the account file let go; the account file wins where both have one
rctx.shots = [{ name: "WoWScrnShot_121126_204259.jpg" }, { name: "WoWScrnShot_120126_100000.jpg" }];
rctx.readNotesFiles([{ text: '{ ["file"] = "WoWScrnShot_120126_100000", ["char"] = "Main-", }' }], null,
  [{ lastModified: 1, text: 'BiSMemoriesCharDB = "{[\\"file\\"]=\\"WoWScrnShot_121126_204258\\",[\\"char\\"]=\\"Alt-\\"},{[\\"file\\"]=\\"WoWScrnShot_120126_100000\\",[\\"char\\"]=\\"Old-\\"}"' }]);
ok(rctx.shots[0].note && rctx.shots[0].note.char === "Alt-", "a copy's caption, one second late, lands");
ok(rctx.shots[1].note && rctx.shots[1].note.char === "Main-", "the account file beats an old copy");

// THE SHARE PICTURE (11 Dec 2026): the words a note gives the card, and the layout - every word on the card, off the
// picture, clear of every other word, big enough to read - for both looks, every size, three monitor shapes
function between(from, to) { const a = all.indexOf(from), b = all.indexOf(to, a); if (a < 0 || b < 0) throw new Error("no " + from); return all.slice(a, b); }
const sctx = {};
vm.createContext(sctx);
let words = 0;
const fakeCtx = () => {
  const c = { font: "", textAlign: "left", calls: [], fillStyle: "", strokeStyle: "", lineWidth: 1, shadowColor: "", shadowBlur: 0,
    imageSmoothingEnabled: true, imageSmoothingQuality: "low",
    measureText(t) { return { width: String(t).length * parseFloat(/(\d+)px/.exec(c.font)[1]) * 0.56 }; },
    fillText(t, x, y) { c.calls.push({ t: String(t), x, y, size: parseFloat(/(\d+)px/.exec(c.font)[1]), align: c.textAlign }); },
    fillRect() {}, strokeRect() {}, drawImage() {}, beginPath() {}, moveTo() {}, arcTo() {}, closePath() {}, fill() {}, arc() {},
    save() {}, restore() {} };
  return c;
};
sctx.document = { createElement: () => ({ width: 0, height: 0, getContext: fakeCtx }) };
vm.runInContext([grab("pretty"), grab("esc"), grab("pad2"), between("var WORDS", "function word("), grab("word"),
  between("var SHARE_SIZES", "var SHARE_KEY")].join("\n"), sctx);
const at = new Date(2026, 11, 6, 10, 26);
const lvl = sctx.shareWords({ at, note: { reason: "levelup", detail: "level 2", zone: "Zephras Isle - Thendal Grove", level: "2", char: "Innervate-", with: [] } }, false);
ok(lvl.title === "Level 2" && lvl.kind === "LEVEL UP" && lvl.zone === "Zephras Isle" && lvl.sub === "Thendal Grove" &&
   lvl.who === "Innervate" && lvl.date === "6 DEC 2026" && lvl.time === "10:26" && lvl.code === "LVL 2" && lvl.crew === "",
   "share words: a level up", JSON.stringify(lvl));
const bossNote = { reason: "boss", detail: "first kill: Houndmaster Grebmar", zone: "Blackrock Depths - Halls of the Law", level: "52",
  char: "Chainheal-CAMWOW US1 Realm 2 PvP", with: ["Dorrin Ashby", "Kestra Vane", "Oswin Thalgrim", "Caelith Dawnmere"] };
const hid = sctx.shareWords({ at, note: bossNote }, false), shown = sctx.shareWords({ at, note: bossNote }, true);
ok(hid.crew === "with 4 friends" && hid.who === "Chainheal", "names hidden by default: a count, and your own name without the realm");
ok(shown.crew.indexOf("Dorrin Ashby") > 0, "ticked: the names");
ok(!JSON.stringify(hid).includes("Dorrin"), "hidden means nowhere on the card");
// SHOW (12 Dec 2026): each line on or off; the guild only from a note that kept one
const gNote = Object.assign({}, bossNote, { guild: "Example Guild" });
const allOn = sctx.shareWords({ at, note: gNote }, false), none = sctx.shareWords({ at, note: gNote }, true, { guild: false, level: false, date: false, group: false });
ok(allOn.guild === "Example Guild" && sctx.shareYou(allOn) === "Chainheal <Example Guild>", "the guild: Chainheal <Example Guild>");
ok(sctx.shareWords({ at, note: bossNote }, false).guild === "" && sctx.shareYou(hid) === "Chainheal", "no guild kept: just the name");
ok(none.guild === "" && none.level === "" && none.date === "" && none.time === "" && none.crew === "" && none.code === "BOS",
   "SHOW all off: no guild, level, date or group - not even with names ticked", JSON.stringify(none));
ok(!JSON.stringify(none).includes("Dorrin") && none.title && none.zone, "and the title and place stay");

// WHO DID WHAT (12 Dec 2026, Arn picked B: role rows). The note's lists, both ways the game writes them: the account file
// (one per line) and a character's copy (one line, after copyText). Real classes from his Scholomance note.
const acctBlock = '{\n["with"] = {\n"Hester Quill",\n"Elspeth Crane",\n"Ivo Larkspur",\n"Petra Dunmore",\n},\n["withClass"] = {\n"PALADIN",\n"MAGE",\n"WARRIOR",\n"WARLOCK",\n},\n' +
  '["withRole"] = {\nfalse,\n"DAMAGER",\n"TANK",\nfalse,\n},\n["class"] = "SHAMAN",\n["char"] = "Chainheal-",\n["role"] = "HEALER",\n["guild"] = "Example Guild",\n["file"] = "WoWScrnShot_121126_134235",\n},';
const fromAcct = ctx.readNotes(acctBlock)["WoWScrnShot_121126_134235"];
ok(JSON.stringify(fromAcct.withClass) === '["PALADIN","MAGE","WARRIOR","WARLOCK"]' && JSON.stringify(fromAcct.withRole) === '[false,"DAMAGER","TANK",false]',
   "the account file: classes and roles, place for place (false kept)", JSON.stringify(fromAcct));
ok(fromAcct.class === "SHAMAN" && fromAcct.role === "HEALER" && fromAcct.guild === "Example Guild", "your class, role and guild");
// a character's copy, as Chainheal's file really writes it (12 Dec 2026, read off disk after Arn's card showed every
// class as "?"): numbered, and a nil simply missing - [2] is a gap here, [3]=false is kept
const oneLine = '{["with"]={[1]="A",[2]="B",[3]="C",[4]="D",},["withClass"]={[1]="PALADIN",[3]="WARRIOR",[4]="WARLOCK",},' +
  '["withRole"]={[1]="TANK",[2]="HEALER",[3]=false,},["file"]="WoWScrnShot_x",["class"]="MAGE"}';
const fromCopy = ctx.readNotes(oneLine)["WoWScrnShot_x"];
ok(JSON.stringify(fromCopy.withClass) === '["PALADIN",false,"WARRIOR","WARLOCK"]' && fromCopy.class === "MAGE",
   "a character's copy ([1]=\"PALADIN\" ...): every class in its place, a gap = false", JSON.stringify(fromCopy.withClass));
ok(JSON.stringify(fromCopy.withRole) === '["TANK","HEALER",false]', "the copy's roles too", JSON.stringify(fromCopy.withRole));
ok(ctx.readNotes('{["withClass"]={},["file"]="e"}')["e"].withClass.length === 0 &&
   ctx.readNotes('{["file"]="n"}')["n"].withRole === null, "an empty list is empty; no list = null");
// THE REAL FILES, when they are on this PC: every note with classes reads one class per person, none lost
{
  const fs2 = require("fs"), path2 = require("path"), root = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account";
  const copies = [];
  try { (function walk(d, depth) { fs2.readdirSync(d).forEach(n => { const p = path2.join(d, n);
    if (fs2.statSync(p).isDirectory()) { if (depth < 4) walk(p, depth + 1); }
    else if (n === "BiSMemories.lua" && /SavedVariables/.test(p)) copies.push(p); }); })(root, 0); } catch (e) {}
  let checked = 0, bad = 0, copiesRead = 0;
  copies.forEach(p => {
    let text = fs2.readFileSync(p, "utf8");
    const inner = /BiSMemoriesCharDB/.test(text) ? lctx.copyText(text) : text;   // a character's copy: unwrap it first
    if (inner !== text && inner) copiesRead++;
    Object.values(ctx.readNotes(inner || text)).forEach(n => {
      if (!n.withClass || !n.withClass.length) return;
      checked++;
      if (n.withClass.length !== (n.with || []).length || n.withClass.some(c => c === false)) bad++;
    });
  });
  if (copies.length) ok(checked > 0 && bad === 0 && copiesRead > 0, "real saves (" + copiesRead + " character copies): " + checked +
    " notes with classes, every person's class read", bad + " short");
  if (copies.length) console.log("  real saves: " + copies.length + " files, " + copiesRead + " copies, " + checked + " notes with classes");
}
ok(fromAcct.class === "SHAMAN" && ctx.readNotes('{["withClass"]={"MAGE"},["file"]="f"}')["f"].class === null,
   "withClass is not mistaken for your own class");
const team = sctx.shareWords({ at, note: fromAcct }, true).team, rows = sctx.shareTeamRows(team);
ok(rows.map(r => r.label + ":" + r.people.map(p => p.name).join("/")).join(" ") ===
   "TANK:Ivo Larkspur HEAL:Chainheal DPS:Elspeth Crane GROUP:Hester Quill/Petra Dunmore",
   "rows by role: tank, heal (you), dps, and GROUP for no role - never a guess", JSON.stringify(rows.map(r => r.label)));
const oldTeam = sctx.shareWords({ at, note: Object.assign({}, fromAcct, { withRole: null, role: null }) }, true).team;
const oldRows = sctx.shareTeamRows(oldTeam);
ok(oldRows.length === 1 && oldRows[0].label === "" && oldRows[0].people.map(p => p.cls).join(",") === "SHAMAN,WARRIOR,PALADIN,MAGE,WARLOCK",
   "no roles kept (every older note): one row, you first, then class order", oldRows[0] && oldRows[0].people.map(p => p.cls).join(","));
const hidTeam = sctx.shareWords({ at, note: fromAcct }, false).team;
ok(hidTeam.filter(p => p.name).map(p => p.name).join() === "Chainheal" && hidTeam.length === 5,
   "names hidden: only your own name; the others are their class tags");
ok(sctx.shareWords({ at, note: fromAcct }, true, { group: false }).team.length === 0, "GROUP off: no team");
const loot = sctx.shareWords({ at, note: { reason: "loot", detail: "|cffa335ee|Hitem:32577:::::70:::::|h[Living Earth Bindings]|h|r", zone: "Karazhan" } }, false);
ok(loot.title === "Living Earth Bindings" && loot.sub === "", "an item link is its name; a zone with no sub-zone", loot.title);
ok(sctx.shareWords({ name: "x.jpg" }, false).title === "A memory", "a picture with no note still makes a card");
const LONG = { at, note: Object.assign({}, bossNote, { detail: "first kill: Lord Victor Nefarius and the whole of Blackwing Lair's last hall",
  zone: "Hyjal Summit - The Throne of Archimonde, the World Tree's Last Stand", char: "Chainhealmasterultra-" }) };
const SHOTS = [["21:9", 3440, 1440], ["16:9", 1920, 1080], ["32:9", 5120, 1440]];
const NOTES = [["level up", { at, note: { reason: "levelup", detail: "level 2", zone: "Zephras Isle - Thendal Grove", level: "2", char: "Innervate-" } }],
  ["boss + crew", { at, note: bossNote }], ["long words", LONG],
  // Arn's card, 12 Dec 2026 ("does not wrap text neat, too cutt off"): a raid death, all 19 names shown, a guild
  ["raid death, 19 names", { at, note: { reason: "death", detail: "died fighting Bandalar, Summit Guardian", zone: "The Rootspire",
    level: "60", char: "Chainheal-", guild: "Example Guild", with: ["Perrin Holloway", "Hollis Greer", "Wilma Thorne", "Orla Finch", "Grisela Holt",
    "Bram Tully", "Osric Penrose", "Tamsin Reed", "Jorun Blackmoor", "Elspeth Crane", "Corwin Hale", "Maren Stroud", "Alric Fenn",
    "Linnet Moss", "Old Magus", "Garrick Wren", "Isolde Marsh", "Edda Rook", "Fenwick Sorrel"] } }]];
// the raid's real classes (his Hyjal note, 10 Dec) and roles as a note from 12 Dec would keep them: role rows in every layout
Object.assign(NOTES[3][1].note, { class: "SHAMAN", role: "HEALER",
  withClass: ["WARRIOR", "DRUID", "WARRIOR", "PALADIN", "WARLOCK", "HUNTER", "WARRIOR", "HUNTER", "ROGUE", "MAGE", "DRUID", "MAGE",
              "WARLOCK", "MAGE", "MAGE", "PRIEST", "PRIEST", "PRIEST", "SHAMAN"],
  withRole: ["TANK", "HEALER", "TANK", "HEALER", "DAMAGER", false, false, false, "DAMAGER", false, "HEALER", false, false, false, false,
             "HEALER", "HEALER", "HEALER", false] });
// WRAPPED, NOT CUT: on the tall sizes these words have the room to wrap whole - none may end in "..."
const WHOLE = { "raid death, 19 names": ["Died fighting Bandalar, Summit Guardian", "Example Guild"], "long words": ["Lord Victor Nefarius"] };
const hit = (a, b) => a.x1 < b.x2 - 1 && b.x1 < a.x2 - 1 && a.y1 < b.y2 - 1 && b.y1 < a.y2 - 1;
let layouts = 0;
for (const look of Object.keys(sctx.SHARE_DRAW)) for (const z of sctx.SHARE_SIZES) for (const [shape, iw, ih] of SHOTS) for (const [what, s] of NOTES) {
  const c = fakeCtx(), name = look + " " + z.key + " " + shape + " " + what;
  const p = sctx.SHARE_DRAW[look](c, z.w, z.h, { naturalWidth: iw, naturalHeight: ih }, sctx.shareWords(s, what !== "boss + crew"));
  layouts++;
  ok(p.x >= 0 && p.y >= 0 && p.x + p.w <= z.w + 0.5 && p.y + p.h <= z.h + 0.5, name + ": the picture on the card");
  ok(Math.abs(p.w / p.h - iw / ih) < 0.01, name + ": the picture whole, never stretched or cut");
  const boxes = c.calls.map(k => {
    const w = k.t.length * k.size * 0.56, x1 = k.align === "right" ? k.x - w : k.align === "center" ? k.x - w / 2 : k.x;
    return { t: k.t, size: k.size, x1, x2: x1 + w, y1: k.y - k.size * 0.8, y2: k.y + k.size * 0.22 };
  });
  words += boxes.length;
  if (z.h >= z.w && WHOLE[what]) {
    const all = c.calls.map(k => k.t).join(" ").replace(/\s+/g, " ");
    WHOLE[what].forEach(wd => ok(all.indexOf(wd) >= 0, name + ": '" + wd + "' wrapped whole, not cut", all.slice(0, 160)));
    // feed and story hold the whole raid; a square holds what fits and says how many more ("+N more"), never cuts silently
    if (look === "clean" && what === "raid death, 19 names")
      ok(all.indexOf("Fenwick Sorrel") >= 0 || (z.key === "square" && /\+\d+ more/.test(all)),
         name + ": all 19 names fit" + (z.key === "square" ? " (or +N more)" : ""), all.slice(-120));
  }
  // EVERY ONE COUNTED: the tags on the card + the "+N more" = the group + you, on every card that shows the team
  if (what === "raid death, 19 names" || what === "boss + crew") {
    const tags = c.calls.filter(k => /^(WAR|PAL|HUN|ROG|PRI|SHA|MAG|LCK|DRU|\?)$/.test(k.t)).length;
    const more = c.calls.map(k => /^\+(\d+) more$/.exec(k.t)).filter(Boolean).reduce((a, m) => a + +m[1], 0);
    const need = s.note.with.length + 1;
    if (tags + more > 0) ok(tags + more === need, name + ": everyone counted (" + tags + " tags + " + more + " more = " + need + ")");
  }
  const pic = { x1: p.x - 6, x2: p.x + p.w + 6, y1: p.y - 6, y2: p.y + p.h + 6 };
  boxes.forEach(b => {
    ok(b.x1 >= -1 && b.x2 <= z.w + 1 && b.y1 >= -1 && b.y2 <= z.h + 1, name + ": '" + b.t + "' on the card");
    ok(!hit(b, pic), name + ": '" + b.t + "' off the picture");
    ok(b.size >= z.w / 160, name + ": '" + b.t + "' big enough to read (" + b.size + "px)");
  });
  for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++)
    ok(!hit(boxes[i], boxes[j]), name + ": '" + boxes[i].t + "' clear of '" + boxes[j].t + "'");
}
console.log("share picture: " + layouts + " layouts, " + words + " words placed");

// A CANVAS ONCE "NOT YOURS" STAYS SO (Arn, 11 Dec 2026: "it just made me click the screnshot" - and nothing saved).
// The browser's rule, as it really behaves: drawing a picture the page opened by itself marks the canvas FOR GOOD;
// resizing or redrawing does not clear it; reading it (getImageData / toDataURL) then throws. A picked file is a blob.
(function () {
  function Canvas(id) { this.id = id; this.marked = false; this.parentNode = null; }
  Canvas.prototype.getContext = function () { const cv = this; return {
    drawImage: img => { if (!String(img.src).startsWith("blob:")) cv.marked = true; },
    getImageData: () => { if (cv.marked) throw new Error("SecurityError"); return {}; } }; };
  Canvas.prototype.toDataURL = function () { if (this.marked) throw new Error("SecurityError"); return "data:image/jpeg;x"; };
  Canvas.prototype.toBlob = function (fn) { fn(this.marked ? null : {}); };
  Canvas.prototype.cloneNode = function () { return new Canvas(this.id); };
  Canvas.prototype.querySelector = function () { return null; };
  const els = {}, downloads = [], said = [];
  const parent = { replaceChild: (nu, old) => { els[old.id] = nu; nu.parentNode = parent; } };
  els.sharecv = new Canvas("sharecv"); els.sharecv.parentNode = parent;
  els.sharesave = {}; els.sharecopy = {};
  const dctx = {
    document: {
      getElementById: id => els[id],
      createElement: t => t === "input" ? { click() { this.files = [{}]; this.onchange(); } }
        : { click() { downloads.push(this.download); }, remove() {} },
      body: { appendChild() {} } },
    Image: function () { const im = this; Object.defineProperty(im, "src", { set(v) { im._src = v; im.onload(); }, get() { return im._src; } }); },
    URL: { createObjectURL: () => "blob:picked" },
    SHARE_DRAW: { pass: (c, w, h, img) => c.drawImage(img) }, sharePick: { look: "pass" },
    shareSize: () => ({ w: 10, h: 10 }), shareWords: () => ({}), shareFileName: () => "card.jpg",
    esc: t => t, shareSay: t => said.push(t), shareNames: false, shareImg: null,
    navigator: { clipboard: { write: () => Promise.resolve(), writeText: t => { clipped.push(t); return Promise.resolve(); } } },
    ClipboardItem: function () {},
    location: { protocol: "file:", pathname: "/C:/Program%20Files%20(x86)/World%20of%20Warcraft/_forever_/Interface/AddOns/BiSMemories/Album/BiSMemories-Album.html" },
  };
  const clipped = [];
  vm.createContext(dctx);
  vm.runInContext(["whereAmI", "shotPath", "clipPath", "pickSay", "handedOver", "freshCanvas", "shareLoad", "shareDraw", "shareHandOver"].map(grab).join("\n") + "\n" +
    between('document.getElementById("sharesave").onclick', 'document.getElementById("x").onclick'), dctx);
  // the page opened the picture by itself: it shows, but marks the canvas
  dctx.shareShot = { name: "WoWScrnShot_120626_102629.jpg", url: "../../../Screenshots/WoWScrnShot_120626_102629.jpg" };
  vm.runInContext("shareShot = this.shareShot; shareLoad(shareShot, shareDraw);", dctx);
  ok(els.sharecv.marked, "a picture the page opened by itself marks the canvas (the browser's rule)");
  els.sharesave.onclick();
  ok(downloads.length === 1 && downloads[0] === "card.jpg", "SAVE IMAGE after the pick: the picture IS saved", JSON.stringify(downloads));
  ok(said.some(t => /saved/.test(t)), "and it says so", said.join(" | "));
  ok(clipped[0] === "C:\\Program Files (x86)\\World of Warcraft\\_forever_\\Screenshots\\WoWScrnShot_120626_102629.jpg",
     "the pick: the picture's whole path on the clipboard first", clipped[0]);
  ok(said.some(t => /<b>File name<\/b> at the bottom.*Ctrl\+V.*not the bar at the top.*<b>Enter/.test(t)), "and the words say where: File name at the bottom, not the bar at the top (Arn pasted it up there)", said.join(" | "));
  ok(/in your Screenshots folder/.test(dctx.pickSay("x.jpg", false)), "no clipboard: the old words");
  dctx.location = { protocol: "https:", pathname: "/x.html" };
  ok(dctx.shotPath("x.jpg") === "x.jpg", "a page that cannot tell where it is: the name alone");
  ok(!els.sharecv.marked, "the canvas on the page now is a fresh one");
  els.sharesave.onclick();
  ok(downloads.length === 2, "a second SAVE needs no second pick");
  // COPY after a pick: the click was used up by the pick, so it asks for one more press
  const pickedFirst = new Canvas("sharecv"); pickedFirst.parentNode = parent; pickedFirst.marked = true; els.sharecv = pickedFirst;
  dctx.shareShot.cutUrl = null;
  said.length = 0;
  els.sharecopy.onclick();
  ok(said.some(t => /press <b>COPY<\/b> again/.test(t)), "COPY after a pick: press COPY again", said.join(" | "));
})();
console.log(pass + " passed, " + fail + " failed");
process.exit(fail ? 1 : 0);

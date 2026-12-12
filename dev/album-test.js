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
const names = ["readNotes", "entryAround", "withOf", "cropOf", "accountOf", "mergeNotes", "newestPerAccount", "kindOf"];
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
const n = ctx.newestPerAccount([
  { path: "WTF/Account/A/91/x/SavedVariables/BiSMemories.lua", text: '["stamp"]=100' },
  { path: "WTF/Account/A/91/y/SavedVariables/BiSMemories.lua", text: '["stamp"]=300' },
  { path: "WTF/Account/B/91/z/SavedVariables/BiSMemories.lua", text: '["stamp"]=200' }]);
ok(n.length === 2 && n[0].account === "A" && n[0].at === 300 && n[1].account === "B", "newest per account, newest first");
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
}
// readNotesFiles: every file read, joined, captions on the pictures already loaded
const rctx = { shots: [{ name: "a.jpg" }, { name: "z.jpg" }], keptFrom: null, remembered: null, rendered: 0,
  readNotes: t => ctx.readNotes(t), mergeNotes: l => ctx.mergeNotes(l),
  remember: n => { rctx.remembered = n; }, render: () => { rctx.rendered++; },
  FileReader: function () { const r = this; r.readAsText = f => { r.result = f.text; r.onload(); }; } };
vm.createContext(rctx);
vm.runInContext("var notes; " + grab("readNotesFiles"), rctx);
let called = 0;
rctx.readNotesFiles([{ text: '{ ["file"] = "a.jpg", ["char"] = "Main-", }' }, { text: '{ ["file"] = "z.jpg", ["char"] = "Alt-", }' }], () => { called++; });
ok(called === 1, "readNotesFiles: then, once");
ok(rctx.shots[0].note && rctx.shots[0].note.char === "Main-" && rctx.shots[1].note && rctx.shots[1].note.char === "Alt-",
   "both accounts' captions on the pictures");
ok(rctx.remembered && rctx.remembered["z"] && rctx.keptFrom === "folder", "and kept for next time");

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
  char: "Chainheal-CAMWOW US1 Realm 2 PvP", with: ["Obeo Blooz", "Exus Vekrah", "Gay Pink", "Binge Worthy"] };
const hid = sctx.shareWords({ at, note: bossNote }, false), shown = sctx.shareWords({ at, note: bossNote }, true);
ok(hid.crew === "with 4 friends" && hid.who === "Chainheal", "names hidden by default: a count, and your own name without the realm");
ok(shown.crew.indexOf("Obeo Blooz") > 0, "ticked: the names");
ok(!JSON.stringify(hid).includes("Obeo"), "hidden means nowhere on the card");
const loot = sctx.shareWords({ at, note: { reason: "loot", detail: "|cffa335ee|Hitem:32577:::::70:::::|h[Living Earth Bindings]|h|r", zone: "Karazhan" } }, false);
ok(loot.title === "Living Earth Bindings" && loot.sub === "", "an item link is its name; a zone with no sub-zone", loot.title);
ok(sctx.shareWords({ name: "x.jpg" }, false).title === "A memory", "a picture with no note still makes a card");
const LONG = { at, note: Object.assign({}, bossNote, { detail: "first kill: Lord Victor Nefarius and the whole of Blackwing Lair's last hall",
  zone: "Hyjal Summit - The Throne of Archimonde, the World Tree's Last Stand", char: "Chainhealmasterultra-" }) };
const SHOTS = [["21:9", 3440, 1440], ["16:9", 1920, 1080], ["32:9", 5120, 1440]];
const NOTES = [["level up", { at, note: { reason: "levelup", detail: "level 2", zone: "Zephras Isle - Thendal Grove", level: "2", char: "Innervate-" } }],
  ["boss + crew", { at, note: bossNote }], ["long words", LONG]];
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
console.log(pass + " passed, " + fail + " failed");
process.exit(fail ? 1 : 0);

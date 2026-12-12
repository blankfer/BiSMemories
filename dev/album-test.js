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
console.log(pass + " passed, " + fail + " failed");
process.exit(fail ? 1 : 0);

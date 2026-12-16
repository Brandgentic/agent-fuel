const fs = require("node:fs"), assert = require("node:assert/strict")
const code = fs.readFileSync("face.js","utf8")
const {fuelColor,fuelFace} = Function(code+"; return {fuelColor,fuelFace}")()
const now = Math.floor(Date.now()/1000)
const data = {version:1,observed:now-30,midnight:now-1,tomorrow:now+10,tokens:123456,
  windows:[{minutes:300,left:30,reset:now+50},{minutes:10080,left:10,reset:now+100}]}
const labels = face=>face.ops.filter(op=>op[0]==="text").map(op=>op[1])
assert.deepEqual([100,51,50,25,10,0].map(fuelColor),["#49E298","#49E298","#F9D34C","#FF993C","#FF625E","#FF625E"])
const normal = labels(fuelFace(data,now,false))
for(const p of ["5-hour","Weekly","30%","10%","123.46K tokens","Today on Mac"]) assert(normal.includes(p),p)
assert(!normal.includes("Daily"))
const small = labels(fuelFace(data,now,true))
assert(small.includes("10%") && !small.includes("30%"))
assert(!labels(fuelFace(data,now+50,false)).includes("30%"))
assert(labels(fuelFace(data,now+100,false)).includes("Waiting for fresh limits"))
assert(labels(fuelFace(data,now+11,false)).includes("Unavailable"))
assert(labels(fuelFace(null,now,false)).includes("Waiting for sync"))
const point = pct=>fuelFace({...data,windows:[{...data.windows[0],left:pct}]},now,false).ops.find(a=>a[0]==="line" && a[3]===fuelColor(pct))[1][0]
assert(point(100)[0]<point(50)[0] && point(50)[0]<point(1)[0])
const details = { ...data,cachedTokens:100000,extra:{
  claude:{observed:now,windows:[{minutes:300,left:99,reset:now+20}]},
  gemini:{observed:now,windows:[{minutes:10080,left:82,reset:now+500}]},
  partner:{observed:now,windows:[{minutes:10080,left:0,reset:now+200}]},
  fable:{observed:now,windows:[{minutes:10080,left:31,reset:now+310}]},
  claudeTokens:12010000,claudeCachedTokens:10000000
}}
const full = fuelFace(details,now,false,true)
assert.equal(full.height,368)
assert.equal(labels(full).filter(s=>s==="Antigravity").length,1)
assert(!labels(full).includes("Claude / GPT") && !labels(full).includes("0%"))
const emptyGemini = {...details,extra:{...details.extra,gemini:details.extra.partner}}
assert(labels(fuelFace(emptyGemini,now,false,true)).includes("0%"))
for(const p of ["Codex","Claude","Fable","Antigravity","Gemini","99%","31%","82%","Tokens today","Cached","Uncached","Total","100K","23.46K","123.46K","10M","2.01M","12.01M"]) assert(labels(full).includes(p),p)
assert(!labels(fuelFace(details,now+21,false,true)).includes("99%"))
const footerValues = d=>labels(fuelFace(d,now,false,true)).slice(-8)
assert.deepEqual(footerValues(details),["Codex","100K","23.46K","123.46K","Claude","10M","2.01M","12.01M"])
assert.deepEqual(labels(fuelFace(details,now+21,false,true)).slice(-8),["Codex","—","—","—","Claude","—","—","—"])
assert.deepEqual(footerValues({...details,cachedTokens:undefined}).slice(0,4),["Codex","—","—","123.46K"])
assert.deepEqual(footerValues({...details,cachedTokens:0}).slice(0,4),["Codex","0","123.46K","123.46K"])
assert.deepEqual(footerValues({...details,incomplete:true}).slice(0,4),["Codex","—","—","—"])
assert.deepEqual(footerValues({...details,cachedTokens:123457}).slice(0,4),["Codex","—","—","123.46K"])
assert(labels(fuelFace(details,now,true)).includes("10%"))
assert(labels(fuelFace(details,now,false)).includes("82%"))
const AsyncFunction = Object.getPrototypeOf(async function(){}).constructor
const source = fs.readFileSync(".build/Codex Fuel.app/Contents/Resources/Agent Fuel.js","utf8")
const fake = new Proxy({}, {get:()=>()=>{}})
let shown, paths = [], marks = 0
class Context {
  setFont(){} setTextColor(){} setTextAlignedCenter(){} setTextAlignedRight(){} setTextAlignedLeft(){}
  drawTextInRect(){marks++} addPath(){} setStrokeColor(){} setLineWidth(){} strokePath(){marks++}
  setFillColor(){} fillEllipse(){}
  fillRect(){assert.fail("Keep the bitmap background transparent for macOS tinting")}
  getImage(){assert.equal(this.opaque,false);assert(marks>0);return this}
}
class Mock { constructor(){return fake} }
class Widget {setPadding(){} addSpacer(){} addImage(){return fake} }
const globals = {FileManager:{local:()=>store,iCloud:()=>store},DrawContext:Context,Size:Mock,Rect:Mock,Point:Mock,Color:Mock,Path:Mock,Font:fake,ListWidget:Widget,Script:{setWidget(w){shown=w},complete(){}},config:{runsInWidget:true}}
const store = {documentsDirectory:()=>"/cloud", libraryDirectory:()=>"/local",joinPath:(a,b)=>a+"/"+b,downloadFileFromiCloud:async f=>paths.push(f),readString:()=>JSON.stringify(details),writeString(){}}
const run = new AsyncFunction(...Object.keys(globals),source)
;(async()=>{
  for(const family of ["large","medium","small"]){
    marks=0
    globals.config.widgetFamily=family
    await run(...Object.values(globals))
    assert(shown.backgroundColor && marks>0)
    assert(shown.refreshAfterDate.getTime()===1000*(now+20))
  }
  assert.equal(paths[0],"/cloud/Agent Fuel Data.json")
  console.log("Gauge and Scriptable adapter tests passed (simulated device APIs)")
})().catch(e=>{ console.error(e); process.exitCode=1 })

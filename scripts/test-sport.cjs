// Run with node scripts/test-sport.cjs. No network, device or personal data required.
const {readFileSync} = require("node:fs");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const html=readFileSync("App/Vita.html","utf8");
const nodes={}, messages=[];
const noop=()=>{};
const context=vm.createContext({
  URL,console,assert,setTimeout:noop,clearTimeout:noop, localStorage:{},navigator:{userAgent:"iOS"},
  document:{addEventListener:noop,activeElement:{matches:()=>false},querySelector:s=>nodes[s]??={
    innerHTML:"",addEventListener:noop,close(){this.open=false},showModal(){this.open=true}
  }},
  window:{scrollTo:noop},webkit:{messageHandlers:{vita:{postMessage:s=>messages.push(JSON.parse(s))}}},
  FormData:class {constructor(f){return new Map(Object.entries(f.data))}}
});
context.window.webkit=context.webkit;
const run=js=>vm.runInContext(js,context);
run(html.split("<script>")[1].split("</script>")[0]);
run(`
  const native={water:850,waterGoal:2000,boostTotal:3,boostCount:1,taken:1,scheduled:2,races:[{name:"Test",day:shift(today,71)}]};
  boot({migrated:true,lessons:[{id:"A",date:today,title:"test",video:"abcdefghijk"}],courseDone:{A:today}},native);
  assert.ok(lesson("A").done[today]);
  const otherDay=shift(today,2);
  act("day",otherDay); act("assignVideo",otherDay); act("schedule","A"); act("schedule","A");
  assert.equal(lessons(today).length,1);
  assert.equal(lessons(otherDay).length,1);
  assert.equal(lesson("A").dates.length,2);
  act("play",JSON.stringify(["A",otherDay]));act("done","A");
  assert.ok(lesson("A").done[otherDay]);
  act("play",JSON.stringify(["A",today]));act("done","A");
  assert.ok(!lesson("A").done[today] && lesson("A").done[otherDay]);
  exportCourse();
`);
context.course=JSON.parse(messages.findLast(m=>m.action==="export").text);
context.shoesFile=process.argv[2]?JSON.parse(readFileSync(process.argv[2],"utf8")):{
 format:"VitaDay.Shoes",version:1,asOf:"2026-01-01",items:[{name:"shoe",base:20},{name:"other",base:10,retired:true}]};
run(`
  assert.equal(course.items.length,2);
  S.lessons=[];importCourse(course);importCourse(course);
  assert.equal(S.lessons.length,1);
  assert.equal(S.lessons[0].dates.length,2);
  changeSlot(S.lessons[0],otherDay,shift(today,4));
  assert.equal(lessons(otherDay).length,0);
  assert.equal(lessons(today).length,1);
  changeSlot(S.lessons[0],today,"");
  assert.equal(S.lessons[0].dates.length,1);
  act("sortHome");act("earlier","week");act("close");
  assert.equal(S.homeOrder[0],"week");
  fromFile("shoes",JSON.stringify(shoesFile));act("acceptShoes");
  previewShoes(shoesFile);assert.equal(importQueue.length,0);
  assert.equal(shoes(true).length,shoesFile.items.length);
  assert.equal(shoes().length,shoesFile.items.filter(s=>!s.retired).length);
  assert.throws(()=>previewShoes({...shoesFile,items:[{name:"a",base:9},{name:"b",base:-1}]}));
  const key=shoes()[0],initialKm=S.shoe[key].base;
  S.manual={old:{day:shoesFile.asOf,km:5,run:true},new:{day:shift(shoesFile.asOf,1),km:7,run:true}};
  S.assign={"manual:old":key,"manual:new":key};
  assert.equal(countShoe(key),km(initialKm+7));
  act("wearIt",JSON.stringify(["new",""]));assert.equal(countShoe(key),initialKm);
  boot(JSON.parse(JSON.stringify(S)),native);assert.equal(orderKeys()[0],"week");
  assert.match(home(),/71<\\/strong>/);
  assert.match(home(),/850/);
  db().daily[today]={short:45,long:46,ratio:.97,avg:76,rhr:52,recovery:100,stress:51,hrv:60,lo:61,hi:73,sleep:310,score:52,deep:70,light:180,rem:60};
  db().evo={level:68,marathon:"4:42:40"};
  for(const pageName of ["home","train","video","gear","load","record","water","day","power","me"]) {
    go(pageName);assert.ok(page.innerHTML.length>100);assert.doesNotMatch(page.innerHTML,/NaN|undefined|Infinity/);
  }
  assert.match(home(),/維持效果/);
  for(const n of [30,90,180,365]) {act("span",String(n));assert.ok(!loadView().includes("NaN"));}
  act("tab","water");
`);
assert.equal(messages.at(-1).name,"water");
console.log("VitaDay Sport tests passed");

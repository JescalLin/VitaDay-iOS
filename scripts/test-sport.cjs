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
  window:{scrollTo:noop,addEventListener:noop},webkit:{messageHandlers:{vita:{postMessage:s=>messages.push(JSON.parse(s))}}},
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
  assert.match(home(),/class="vid" aria-label="已排影片"/);
  lesson("A").dates=[shift(today,7)];
  assert.doesNotMatch(home(),/已排影片|class="vid"/);
  lesson("A").dates=[];
  assert.doesNotMatch(home(),/已排影片|class="vid"/);
  addDate(lesson("A"),week(today)[6]);
  assert.match(home(),/class="vid" aria-label="已排影片"/);
  changeSlot(lesson("A"),week(today)[6],"");
  assert.doesNotMatch(home(),/已排影片|class="vid"/);
  assert.equal(photoURL("http://cdn.example.com/show?id=a#test"),"https://cdn.example.com/show?id=a");
  for(const url of ["file:///x","https://user:pass@cdn.example.com","https://127.0.0.1/a","javascript:alert(1)"])
    assert.throws(()=>photoURL(url));
  previewShoes({format:"VitaDay.Shoes",version:1,items:[{name:"photo",base:2,imageUrl:"https://cdn.example.com/a"}]});
  assert.equal(importQueue[0].photoURL,"https://cdn.example.com/a");
  S.lessons=[];importCourse(course);importCourse(course);
  assert.equal(S.lessons.length,1);
  assert.equal(S.lessons[0].dates.length,2);
  changeSlot(S.lessons[0],otherDay,shift(today,4));
  assert.equal(lessons(otherDay).length,0);
  assert.equal(lessons(today).length,1);
  changeSlot(S.lessons[0],today,"");
  assert.equal(S.lessons[0].dates.length,1);
  act("sortHome");storeOrder(["week","race"]);act("close");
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
  // Historical and newly synced activities count once. A plan alone never checks in.
  const past=shift(today,-12);
  act("day",past);
  db().plan.a={day:past,km:5,name:"run"};
  db().activities.ride={run:false,km:5,day:past};
  assert.match(dayView(),/標記已完成/);
  assert.equal(checkedWorkout(past),false);
  db().activities.empty={run:true,km:0,sec:0,day:past};
  assert.equal(syncedRun(past),false);
  db().activities.a={run:true,km:3,sec:1100,day:past};
  native.coros=db();
  refresh(native);
  assert.match(page.innerHTML,/已完成 · COROS 自動打卡/);
  assert.doesNotMatch(dayView(),/標記已完成/);
  db().activities.b={run:true,sec:500,day:today};
  db().activities.c={run:true,km:5,day:otherDay};
  assert.equal(checkedWorkout(today),true);
  assert.equal(checkedWorkout(otherDay),false);
  assert.equal(S.workDone?.[past],undefined);
  assert.match(home(),/checked/);
  assert.doesNotMatch(train(),/不適/);
  S.assign.a=key; S.assign["COROS:a"]=key; S.assign.b="other";
  act("deleteShoe",key);assert.ok(S.shoe[key]);act("confirmShoe",key);
  assert.ok(!S.shoe[key]&&!Object.values(S.assign).includes(key));
  assert.equal(S.assign.b,"other");assert.equal(dayRuns(past),3);
  assert.ok(S.manual.old && db().activities.a);
  act("tab","home");
  act("hideCard","water");
  assert.doesNotMatch(home(),/data-home="water"|運動與裝備/);
  assert.ok(S.features.water);
  boot(JSON.parse(JSON.stringify(S)),native);
  assert.ok(isHidden("water"));
  toggleCard("water");assert.match(home(),/data-home="water"/);
  act("resetCards");act("close");assert.equal(orderKeys()[0],"race");
  native.hydration={day:today,total:850,goal:2000,presets:[{id:"p",ml:250,name:"cup"}],entries:[]};
  act("tab","water");
  assert.match(page.innerHTML,/快速打卡/);
  assert.ok(!dlg.open);
  act("logDrink","p");
`);
assert.equal(messages.at(-1).action,"drink");
assert.equal(messages.at(-1).op,"add");
run(`
  receiveWater({...native.hydration,total:1100,entries:[{id:"e",name:"cup",time:"10:00",ml:250}]});
  assert.equal(waterTotal(),1100);assert.match(page.innerHTML,/10:00/);
  selectWater(past);receiveWater({...native.hydration,day:past,total:600});
  assert.equal(waterTotal(),1100);assert.match(page.innerHTML,/600/);
  assert.doesNotMatch(page.innerHTML,/快速打卡/);
  act("tab","train");act("tool","water");
  assert.equal(view,"water");assert.equal(drinkDate,"");
  act("askDrink","e");act("deleteDrink","e");
`);
assert.equal(messages.at(-1).op,"remove");
assert.ok(!messages.some(m=>m.action==="native" && m.name==="water"));
run(`
  boot({migrated:true,homeOrder:["week","coach"]},{monthlyGoalKM:80});
  today="2026-12-26";
  db().plan.a={day:today,name:"E 25分鐘｜補充有氧",km:3.3};
  db().activities.dec23={day:"2026-12-23",run:true,km:7.01};
  db().activities.nov={day:"2026-11-30",run:true,km:8};
  assert.equal(session(today).type,"E");
  assert.match(dayCell(today),/>E</);
  assert.doesNotMatch(dayCell(today),/checked|>X</);
  assert.match(home(),/今日 · 待完成/);
  assert.doesNotMatch(home(),/✓ 已完成/);
  assert.equal(monthDistance(),7.01);
  assert.match(goalStatus(),/72.99 km/);
  assert.equal(planLabel({type:"X",work:"重訓",external:true}),"肌力");
  assert.equal(watchType("LSD 90分鐘"),"L");
  act("tab","record");act("focus","2026-12-23");
  assert.equal(view,"record");assert.match(dayPreview(dateFocus),/已完成/);
  act("focus",today);assert.match(dayPreview(dateFocus),/待完成/);
  act("day",today);assert.equal(view,"day");
  act("tab","boost");assert.match(page.innerHTML,/單次跑 5K/);
  db().activities.before={day:today,run:true,km:9};
  for (const m of missions) act("takeQuest",m.id);
  act("claimQuest","run5");assert.equal(bonusXP(today),0);
  db().activities.bike={day:today,run:false,km:15};
  db().activities.first={day:today,run:true,km:3};
  S.manual.second={day:today,run:true,km:2};
  assert.equal(questProgress(missions[0]),3);
  assert.equal(questProgress(missions[1]),5);
  assert.equal(questProgress(missions[2]),1);
  assert.match(home(),/今日 · 已完成/);
  today="2026-12-27";
  db().activities.next={day:today,run:true,km:5};
  const oldXP=xp();
  act("claimQuest","run5");act("claimQuest","run5");act("takeQuest","run5");
  assert.equal(xp(),oldXP+60);assert.ok(!S.quests.run5);
  act("claimQuest","sum10");
  assert.equal(bonusXP(today),140);
  S=JSON.parse(JSON.stringify(S));
  assert.equal(xp(),oldXP+140);
  today="2027-01-01";
  assert.equal(monthDistance(),0);assert.equal(monthlyGoal(),80);
  S.manual.jan={day:today,run:true,km:1.8};
  assert.equal(questProgress(missions[2]),3);
  act("claimQuest","days3");assert.equal(bonusXP(today),100);
  act("takeQuest","run5");act("dropQuest","run5");assert.ok(!S.quests.run5);
  act("tab","me");act("toggle","boost");
  assert.doesNotMatch($("#nav").innerHTML,/data-v="boost"/);
  assert.equal(bonusXP(today),100);
`);
run(`
  assert.equal(levelOf(0),1);assert.equal(levelOf(499),1);assert.equal(levelOf(500),2);
  assert.equal(levelOf(124500),250);assert.equal(levelOf(800000),250);
  assert.match(levelText(124500),/最高等級/);
  assert.equal(new Set(tiers.map(([lv])=>outfit(lv))).size,12);
  assert.equal(questHistory().filter(q=>q.status==="claimed").length,3);
  assert.equal(questHistory().filter(q=>q.status==="dropped").length,1);
  S.questAwards["2020-01-01"]={run5:60};
  assert.equal(questHistory().filter(q=>q.status==="claimed").length,4);
  assert.match(me(),/我的成就/);
  S.xp["2020-01-01"]=200000;
  assert.match(home(),/LV 250/);assert.match(boostPage(),/最高等級/);
  S.brand="COROS";S.manual={};S.tests=[{km:42.195,day:"2025-01-01",sec:16000}];
  const original={run:true,day:"2026-01-01",km:21.3,sec:7500,kind:"city run",sport:100};
  db().activities={"cactivity-999999999999999999":original,short:{...original,km:4.99,sec:1000},
    five:{...original,km:5.01,sec:1450},bike:{...original,km:10,run:false,sec:350},
    long:{...original,km:11,sec:1900},future:{...original,day:"2099-10-01",km:10,sec:5}};
  const r1=recordsForRuns();
  assert.equal(r1[0].time,1450);assert.equal(r1[1],null);assert.equal(r1[2].time,7500);
  assert.equal(r1[3].time,16000);
  S.corosPR=parsePR(["5 km: 22:15 (2026-01-01, activity 999999999999999999)",
    "10 km: 47:42 (2026-01-01, activity 999999999999999999)",
    "Half marathon: 2:02:12 (2026-01-01, activity 999999999999999999)",
    "Marathon: 4:14:52 (2025-01-01, activity 11111)"].join("\\n"));
  const r2=recordsForRuns();
  assert.equal(r2[0].time,1335);assert.equal(r2[0].kind,"city run");
  assert.equal(r2[1].time,2862);assert.equal(r2[2].time,7332);assert.equal(r2[3].time,15292);
  act("go","achievements");
  act("bestRun",0);assert.match(dlg.innerHTML,/city run/);
  assert.match(dlg.innerHTML,/FIT/);act("close");
  for(const subpage of ["medals","quests","best"]){
    act("trophyTab",subpage);
    assert.doesNotMatch(page.innerHTML,/NaN|undefined|Infinity/);
  }
  assert.equal(thinTrack([[0,0],[100,200]]),null);
  const line=thinTrack(Array.from({length:1200},(_,i)=>[1+i/10000,2]));
  assert.equal(line.length,500);
  assert.equal(line.at(-1)[0],1.1199);
  assert.match(trackSVG(line),/polyline/);
  assert.throws(()=>saveTrack({...r2[0],sport:101},line));
  const fit=new Uint8Array(46), bytes=new DataView(fit.buffer);
  fit[0]=14;bytes.setUint32(4,30,true);fit.set([46,70,73,84],8);
  fit.set([64,0,0,20,0,2,0,4,133,1,4,133],14);
  bytes.setInt32(27,268435456,true);bytes.setInt32(31,1073741824,true);
  bytes.setInt32(36,268435457,true);bytes.setInt32(40,-1073741824,true);
  assert.equal(fitPoints(fit)[0][0],22.5);assert.equal(fitPoints(fit)[1][1],-90);
  assert.throws(()=>fitPoints(fit.slice(0,38)));
`);

// Permanent mileage, inventory, once-only claims and native audio buffers.
run(`{
  boot({migrated:true},{});
  today="2026-12-31";
  S.features={water:false,boost:true,supp:false};
  S.sources.COROS.activities={
    old:{day:"2026-12-10",km:39.999,run:true},
    bike:{day:today,km:100,run:false},
    future:{day:"2027-01-02",km:100,run:true}
  };
  S.sources.Garmin.activities={other:{day:"2026-12-10",km:39.99,run:true}};
  assert.equal(fortyProgress().ready,0);
  act("fortyClaim");assert.equal(S.forty,undefined);
  S.manual.step={day:today,km:0.001,run:true};
  const rand=Math.random;
  Math.random=()=>0.25;
  const initial=xp();
  assert.equal(fortyProgress().ready,1);
  act("fortyClaim");act("fortyClaim");
  assert.equal(xp(),initial+100);
  assert.equal(S.forty.double,1);
  assert.equal(fortyProgress().next,40000);
  act("fortyAsk","double");act("fortyUse","double");
  assert.equal(todayXP(),(initial+100)*2);
  assert.match(missionHistoryView(questHistory()),/已領取 .200 XP/);
  assert.match(fortyPanel(),/每輪 .200 XP/);
  S.questAwards={[today]:{run5:60}};
  assert.equal(todayXP(),(initial+160)*2);
  S=JSON.parse(JSON.stringify(S));
  const previous=xp();
  today="2027-01-01";
  assert.equal(todayXP(),0);
  assert.match(missionHistoryView(questHistory()),/已領取 .200 XP/);
  assert.match(fortyPanel(),/每輪 .100 XP/);
  S.sources.Garmin.activities.another={day:today,km:82.35,run:true};
  Math.random=()=>0.8;
  act("fortyClaim");act("close");
  Math.random=rand;
  assert.equal(fortyProgress().partial,2350);
  assert.equal(fortyProgress().next,37650);
  assert.equal(S.forty.token,2);
  act("fortyAsk","token");act("fortyUse","token");act("fortyUse","token");
  assert.equal(S.forty.token,1);
  assert.equal(xp(),previous+280);
  S.forty.double=2;
  act("fortyAsk","double");act("fortyUse","double");act("fortyAsk","double");act("fortyUse","double");
  assert.equal(S.forty.double,1);
  assert.equal(todayXP(),480);
  act("toggle","boost");act("toggle","boost");
  assert.equal(S.forty.claimed,3);
  const record=S.sources.Garmin.activities.another;
  delete S.sources.Garmin.activities.another;
  act("fortyClaim");
  S.sources.Garmin.activities.another=record;
  act("fortyClaim");assert.equal(S.forty.claimed,3);
  assert.match(missionHistoryView(questHistory()),/40 公里/);
  assert.equal(beatPrefs().spm,180);
  for (const rate of [60,137,170,180,191,240]) {
    const wave=cadenceWave(rate,100,true);
    const pcm=new Int16Array(wave.buffer,44);
    assert.equal(pcm.length,Math.round(24000*240/rate));
    assert.equal(new DataView(wave.buffer).getUint32(40,true),pcm.length*2);
    let clicks=0,last=-1000;
    for(let i=0;i<pcm.length;i++) if(Math.abs(pcm[i])>400){
      if(i-last>1000)clicks++;
      last=i;
    }
    assert.equal(clicks,4);
    if(rate===180)assert.equal(pcm.length,32000);
  }
  changeBeat("spm",59);assert.equal(S.cadence.spm,60);
  changeBeat("spm",241);assert.equal(S.cadence.spm,240);
  act("beatPreset","180");act("beatAccent");assert.ok(S.cadence.accent);
  assert.equal(S.cadence.spm,180);
  assert.match(beatControls(),/開始節拍/);
  cadenceState(180);assert.match(beatControls(),/停止節拍/);cadenceState(0);
}`);
console.log("40 km, XP items and PCM timing passed");
console.log("VitaDay Sport tests passed");
// Synthetic FIT and ZIP samples. Drive the actual watch bridge without credentials or network.
Object.assign(context,{Blob,DecompressionStream,atob,TextDecoder});
const {execFileSync}=require("node:child_process");
const archives=execFileSync("python3",["-c",`
from io import BytesIO
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED
from base64 import b64encode
import struct
data=bytearray(46)
data[0]=14
struct.pack_into("<I4s",data,4,30,b".FIT")
data[14:26]=bytes([64,0,0,20,0,2,0,4,133,1,4,133])
struct.pack_into("<BiiBii",data,26,0,170000000,970000000,0,170050000,970090000)
print(b64encode(data).decode())
for method in [ZIP_STORED,ZIP_DEFLATED]:
 b=BytesIO()
 with ZipFile(b,"w",compression=method) as z:
  z.writestr("note.txt","test")
  z.writestr("files/701_ACTIVITY.FIT",data)
 print(b64encode(b.getvalue()).decode())
`]).toString().trim().split("\n");
context.archives=archives;
const damaged=Buffer.from(archives[2],"base64");
damaged[damaged.lastIndexOf(Buffer.from("PK\x01\x02"))+16]^=1;
context.damaged=damaged.toString("base64");
run(`(async()=>{
  for(const sample of archives) assert.equal(fitPoints(await activityFile(sample)).length,2);
  await assert.rejects(activityFile(damaged));
  await assert.rejects(activityFile(archives[1].slice(0,70)));
  const originalRPC=rpc, seen=[];
  let status=200, token="test-token", requests=0;
  const activity=(activityId,typeKey,day=today)=>({activityId,activityType:{typeKey},
    startTimeLocal:day+" 12:10:00",distance:5000,duration:1500,activityName:"Test run"});
  rpc=async(action,args)=>{
    if(action==="secret")return "test-key";
    if(action==="fitLink"){seen.push(args.label);return "FIT https://example.test/run.fit"}
    if(action==="fitData")return archives[0];
    assert.equal(action,"net");
    const {url,headers,method}=args;
    assert.equal(headers.Accept,"*/*");
    assert.equal(new URL(url).origin,base);
    if(method==="POST"){
      requests++;
      assert.equal(headers.Authorization,"ApiKey test-key");
      return {status,body:token};
    }
    assert.equal(headers.Authorization,"Bearer test-token");
    if(url.includes("activities/search"))return {status:200,body:JSON.stringify([
      activity(701,"trail_running"),activity(702,"treadmill_running"),activity(703,"cycling"),
      activity(704,"running",shift(today,-1600)),activity(705,"track_running"),activity(706,"running"),
      activity(707,"running",shift(today,1)),activity(708,"virtual_running"),activity(709,"indoor_running")
    ])};
    if(url.includes("download-service")){
      const id=url.split("/").at(-1);
      seen.push(id);
      return {status:200,body:id==="705"?damaged:archives[2]};
    }
    if(url.includes("sleep-service"))return {status:200,body:JSON.stringify([{calendarDate:today,sleepTimeSeconds:25200}])};
    if(url.includes("hrv-service"))return {status:200,body:JSON.stringify({hrvSummaries:[{calendarDate:today,lastNightAvg:65}]})};
    return {status:204,body:""};
  };
  boot({migrated:true,brand:"Garmin"},native);
  await syncWatch();
  assert.equal(S.linked,true);assert.equal(seen.length,0);
  assert.equal(db().daily[today].sleep,420);assert.equal(db().daily[today].hrv,65);
  assert.equal(syncedRun(today),true);
  act("autoFit","Garmin");
  token=JSON.stringify({access_token:"test-token"});
  await syncWatch();
  assert.equal(requests,2);
  assert.equal(seen.join(","),"701,705,706,704");
  assert.equal(S.tracks["Garmin:g701"].length,2);
  assert.equal(S.tracks["Garmin:g706"].length,2);
  assert.equal(S.tracks["Garmin:g705"],undefined);
  assert.match(S.fitStatus.Garmin,/1 場未取得/);
  assert.ok(!JSON.stringify(S).includes("test-token"));
  act("runInfo","g701");act("clearTrack");act("close");
  assert.equal(fitCandidates("Garmin",true).length,1);
  await syncWatch();
  assert.equal(seen.length,4);
  assert.equal(Object.keys(db().activities).length,9);
  status=401;
  await syncWatch();
  assert.equal(S.tracks["Garmin:g706"].length,2);
  assert.equal(busy,"");
  assert.equal(routeJob,false);
  await assert.rejects(garminSession("test-key"),/授權/);
  status=429;
  await assert.rejects(garminSession("test-key"),/稍後/);
  const runRow={run:true,day:today,sport:100,km:5,sec:1800};
  const coros={...native,connected:true,activityImportID:"1",coros:{...empty(),activities:{
    "cactivity-701":runRow,"cactivity-702":{...runRow,sport:101},"703":{...runRow,sport:102}
  }}};
  boot({migrated:true,autoFit:{COROS:true}},coros);
  for(let i=0;i<20 && routeJob;i++) await Promise.resolve();
  assert.equal(seen.slice(4).sort().join(","),"701,703");
  assert.equal(S.tracks["COROS:701"].length,2);
  refresh(coros);
  refresh({...coros,activityImportID:"2"});
  assert.equal(seen.length,6);
  assert.equal(routeJob,false);
  // Historical IDs survive a paused batch, quota failure and app restart.
  const old=shift(today,-2500);
  const historical={...runRow,day:old};
  db().activities["800"]=historical;
  db().activities["801"]=historical;
  db().activities["802"]=historical;
  S.noTrack={"COROS:802":true};
  assert.equal(fitCandidates("COROS",true).length,2);
  const before=seen.length;
  const netMock=rpc;
  rpc=async(action,args)=>{
    if(action==="fitLink")pauseFit=true;
    return netMock(action,args);
  };
  await syncRoutes("COROS");
  assert.equal(seen.length,before+1);
  assert.match(S.fitStatus.COROS,/已暫停/);
  assert.equal(fitCandidates("COROS",true).length,1);
  S=JSON.parse(JSON.stringify(S));
  rpc=async(action,args)=>{
    if(action==="fitLink")throw Error("COROS quota");
    return netMock(action,args);
  };
  await syncRoutes("COROS");
  assert.match(S.fitStatus.COROS,/額度/);
  rpc=async(action,args)=>action==="activityHistory"?{...coros,historyComplete:true}:netMock(action,args);
  await syncRoutes("COROS",null,true);
  assert.equal(fitCandidates("COROS",true).length,0);
  assert.equal(seen.length,before+2);
  assert.ok(!S.tracks["COROS:802"]);
  let pages=0;
  await indexGarmin({json:async url=>{
    const start=Number(new URL("https://example.org"+url).searchParams.get("start"));
    pages++;
    return Array.from({length:Math.min(100,Math.max(0,1041-start))},(_,i)=>activity(9000+start+i,"running",old));
  }});
  assert.equal(pages,12);
  assert.ok(S.sources.Garmin.activities.g10040);
  let reads=0;
  await indexCoros({history:async(first,end)=>{
    reads++;
    if(reads===1)return "Sport Records (51 records)\\n1. Run — "+end+"\\nLabelId: 973\\nSportType: 100";
    if(reads===2)return "Sport Records (1 record)\\n1. Run — "+end+"\\nLabelId: 973\\nSportType: 100";
    return "Sport Records (0 records)";
  }});
  assert.ok(reads>3 && db().activities["973"] && !S.fitBefore);
  const nativeRound={id:"123",day:8,completed:2,tasks:[{done:false,title:"散步",minutes:2,swap:true}]};
  const state={...native,boostTotal:1,boostCount:0,round66:nativeRound};
  boot({migrated:true},state);
  act("tab","boost");
  assert.match(page.innerHTML,/第 8 \\/ 66 天/);
  assert.match(page.innerHTML,/散步/);
  rpc=async(action,args)=>{
    assert.equal(action,"daily66");assert.equal(args.index,0);assert.equal(args.id,"123");
    return {...state,boost:true,boostCount:1,round66:{...nativeRound,tasks:[{done:true,title:"散步"}]}};
  };
  await act("task","0");
  assert.ok(boostDone());assert.equal(dailyCount(),1);assert.equal(S.boost,undefined);
  boot({migrated:true},{connected:true});
  db().activities["cactivity-901"]={kind:"DO_NOT_SHARE",day:today,km:6.5,sec:2400,run:true};
  S.tests=[{km:10,sec:2700,day:today}];
  S.tracks={private:[[22,123],[23,124]]};
  rpc=async action=>{
    assert.equal(action,"coachWeek");
    return {acts:"1. Run — "+today+"\\nLabelId: 901\\nSportType: 100\\nDistance: 6.5 km\\nDuration: 40:00",
      sleep:today+"\\nMain Sleep (asleep): 5h 30m",rec:"Recovery: 44%"};
  };
  await refreshCoach();
  const data=coachData();
  assert.equal(data.daily.at(-1).sleepMin,330);
  assert.equal(data.daily.at(-1).recovery,44);
  assert.equal(data.runKm.today,6.5);
  assert.ok(data.fitness.pace.E);
  const full=coachRequest("訓練",data), general=coachRequest("訓練",null);
  assert.equal(full.store,false);
  assert.ok(!JSON.stringify(full).match(/DO_NOT_SHARE|private|cactivity-/));
  assert.ok(!general.instructions.includes("runKm"));
  assert.throws(()=>coachAnswer({status:401}),/金鑰/);
  assert.throws(()=>coachAnswer({status:429}),/額度/);
  assert.equal(coachAnswer({status:200,body:JSON.stringify({status:"completed",
    output:[{role:"assistant",type:"message",content:[{type:"output_text",text:"完成"}]}]})}),"完成");
  coach.history.push({q:"私密",answer:"內容",via:"OpenAI"});
  resetCoach();
  assert.equal(coach.live,null);
  assert.equal(coach.history.length,0);
  rpc=originalRPC;
})()`).then(()=>console.log("FIT sync passed: Garmin ZIP, COROS, skips, retries, partial data and authorization"))
  .catch(e=>{console.error(e);process.exitCode=1});

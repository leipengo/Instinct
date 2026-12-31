'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const C=require('../web/core.js'),reply=require('../web/playback.json');
const apps={chrome:'Chrome',notes:'备忘录',code:'VS Code'};
function fresh(extra={}){return new C.Session(apps,{client:'codex',ids:['chrome','notes'],keyboard:false,changes:false,minutes:15,...extra},0);}
function fill(s){
  s.consume({id:'chrome',op:'open'},30);s.consume({id:'notes',op:'open'},50);
  for(let n=0;n<9;n++){
    const id=n%2?'notes':'chrome';
    s.consume({op:'focus',id},1000*n+400);
    if(id==='chrome'&&n<8)s.consume({op:'change',id},1000*n+600);
  }
  return s;
}
test('recorded reply is strict JSON and matches the synthetic sequence',()=>{
  const s=fill(fresh({changes:true}));assert.deepEqual({...s.summarize(),materials:3},reply.observed.input);
  assert.equal(C.response(JSON.stringify(reply.quiet.model)).decision,'wait');
  assert.equal(C.response(JSON.stringify(reply.observed.model)).decision,'suggest');
  assert.equal(C.answer(reply.plain),reply.plain.trim());
});
test('no local classification and no duplicate call after wait',()=>{
  const s=fill(fresh());
  assert.equal(s.status,'armed');assert.equal(s.result,null);
  assert.equal(s.startDecision(19000),null);
  assert.ok(s.startDecision(20200));s.resolve('{"decision":"wait"}',22000);
  assert.equal(s.result,null);assert.equal(s.startDecision(500000),null);
  s.consume({op:'focus',id:'notes'},500010);
  assert.ok(s.startDecision(500020));s.resolve(JSON.stringify(reply.observed.model),500100);
  assert.equal(s.result.activity,reply.observed.model.activity);
});
test('single visit can be judged without a rule threshold',()=>{
  const s=fresh();assert.equal(s.startDecision(20000),null);
  s.consume({op:'focus',id:'notes'},20001);assert.ok(s.startDecision(20002));assert.equal(s.calls,1);
  assert.equal(s.startDecision(21000),null);
});
test('no keyboard or clipboard flags unless opted in',()=>{
  const s=fill(fresh());
  assert(!s.consume({op:'change',id:'chrome'},11000));
  assert(!s.consume({op:'period',id:'chrome',active:true},28500));
  for(const row of s.summarize().apps)assert.deepEqual(Object.keys(row),['name','opens','exits','visits']);
  assert(!s.consume({op:'focus',id:'code'},30000));assert(!s.consume({op:'focus',id:'notes',value:'x'},30001));
  assert(!s.consume({op:'change',id:'notes',content:'x'},30001));assert(!s.consume({op:'period',id:'chrome',code:40},35000));
});
test('only intervals in selected foreground are eligible, no raw counts',()=>{
  const s=fresh({keyboard:true,changes:true});
  s.consume({op:'focus',id:'notes'},100);
  assert(!s.consume({op:'change',id:'chrome'},5000));
  assert(!s.consume({op:'period',id:'notes',active:true},6000));
  assert(s.consume({op:'period',id:'notes',active:false},15110));
  assert.equal(s.summarize().apps[0].keyboard,'quiet');
  assert(s.consume({op:'period',id:'notes',active:true},30110));
  assert.equal(s.summarize().apps[0].keyboard,'active');
  assert(!('periods' in s.summarize().apps[0]));
  assert(s.consume({op:'focus',id:'chrome'},30500));assert.equal(s.summarize().apps[0].keyboard,'unknown');
});
test('pause, cancel, expiry and clear reject late data',()=>{
  const s=fill(fresh({minutes:5}));s.startDecision(24000);s.pause();
  assert(!s.consume({op:'focus',id:'notes'},40000));s.resolve(JSON.stringify(reply.observed.model),42000);
  assert.equal(s.result,null);assert(s.resume(50000));assert(!s.resume(300000));s.close();
  assert.equal(s.last,'');assert.equal(s.client,'');assert.equal(s.rows.size,0);assert.equal(s.route.length,0);
  assert.equal(s.startDecision(80000),null);assert(!s.consume({op:'open',id:'chrome'},90500));
});
test('scope boundaries and route size',()=>{
  for(const x of [{ids:[]},{client:''},{client:'unknown'},{minutes:2},{ids:['chrome','chrome']},{ids:['missing']},{keyboard:'true'},{changes:4}])assert.throws(()=>fresh(x));
  const s=fresh();for(let i=0;i<36;i++)s.consume({op:'focus',id:i%2?'notes':'chrome'},i*300);
  assert.equal(s.route.length,12);
  s.consume({op:'focus',id:''},12000);s.consume({op:'focus',id:'chrome'},12100);
  assert.deepEqual(s.route,['Chrome']);
});
test('cost cap, no follow-up prompt, no substitute decision on failure',()=>{
  const s=fresh();for(let i=0;i<3;i++){
    const t=21000+420000*i;
    s.consume({op:'open',id:'chrome'},t);assert(s.startDecision(t));s.resolve('{"decision":"wait"}',t+100);
  }
  s.consume({op:'open',id:'chrome'},890000);assert.equal(s.startDecision(890005,true),null);
  const bad=fill(fresh());bad.startDecision(21000);bad.resolve('{"decision":"ask"}',23000);
  assert.equal(bad.status,'failed');assert.equal(bad.client,'');assert.equal(bad.result,null);
  for(const x of [{...reply.observed.model,more:1},{decision:'ask'},{decision:'wait',text:'x'},{...reply.observed.model,task:'https://example.org'},{...reply.observed.model,activity:'<img>'}])assert.throws(()=>C.response(JSON.stringify(x)));
});
test('desktop interface contains no chat or file input',()=>{
  const raw=fs.readFileSync(path.resolve(__dirname,'../web/index.html'),'utf8');
  assert(!/<textarea|contenteditable|<input(?! type="checkbox")/i.test(raw));
  assert.match(raw,/一键授权/);assert.match(raw,/这次不用/);
  for(const f of ['app.js','core.js','card.js','lite.js']){
    const js=fs.readFileSync(path.resolve(__dirname,'../web/'+f),'utf8');
    assert(!/localStorage|sessionStorage|innerHTML|readText\(|execCommand|fetch\(|XMLHttpRequest/.test(js));
  }
});
test('strict proposal actions, file names, client and immutable scope',()=>{
  const value=reply.observed.model;
  const names=['集合.txt','路线.md','提醒.txt'];
  const grant={route:'save',ticket:'12345678-1234-4234-b234-123456789abc',client:'codex',action:'organize',file:'Instinct-abcdef123456.txt',names};
  for(const v of [{...value,action:'send'},{...value,action:null},{...value,task:'换一个任务'},{...value,filename:'a.txt'}])assert.throws(()=>C.response(JSON.stringify(v)));
  for(const a of [undefined,['a.pdf'],['../a.txt'],['A.md','a.md'],['.private.md'],['a.txt\n'],['test\u202e.txt'],Array(9).fill(0).map((_,i)=>i+'.md')])assert.throws(()=>C.materialNames(a));
  for(const x of [null,{}, {ticket:'blank'},{action:'create'},{client:'claude'},{names:[]},{names:[...names].reverse()},{file:'../another.txt'},{cmd:'something'}]){
    if(x&&Object.keys(x).length===0)continue;
    assert.throws(()=>C.authorize(value,x?{...grant,...x}:x,'codex',names));
  }
  const scoped=C.authorize(value,grant,'codex',names);
  assert(Object.isFrozen(scoped)&&Object.isFrozen(scoped.names));
  assert.throws(()=>C.authorize(value,{...grant,names:[]},'codex',[]));
  assert.equal(C.authorize(reply.create.model,{...grant,action:'create',names:[]},'codex',[]).action,'create');
});
test('a model response cannot masquerade as a saved file',()=>{
  const saved={route:'save',text:reply.plain,verified:true,summary:'新建文件',file:'Instinct-abcdef123456.txt'};
  assert.equal(C.receipt(saved,saved.file),reply.plain);
  for(const v of [{verified:false},{verified:1},{summary:''},{text:'\u0000text'},{file:'other'},{text:'x'.repeat(65537)}])assert.throws(()=>C.receipt({...saved,...v},saved.file));
});

test('changing client drops pending reply, previous signals and route without resetting budget or expiry',()=>{
 const active=fill(fresh({minutes:5,changes:true}));
 const expiry=active.until;assert(active.startDecision(20000));active.switchTo('claude',21000);
 active.resolve(JSON.stringify(reply.create.model),21100);
 assert.equal(active.result,null);assert.equal(active.calls,1);assert.equal(active.until,expiry);
 assert.deepEqual(active.summarize(),{apps:[],foreground:[]});
 assert.equal(active.startDecision(54000),null);
 active.consume({op:'focus',id:'notes'},55000);
 assert.deepEqual(JSON.parse(active.startDecision(55001)).foreground,['备忘录']);
 assert.equal(active.calls,2);active.switchTo('codex',56000);
 assert.throws(()=>active.switchTo('codex',57000));assert.throws(()=>active.switchTo('other',58000));
 active.consume({op:'focus',id:'chrome'},79000);assert(active.startDecision(79001));
 assert.throws(()=>active.switchTo('claude',79002));assert.equal(active.calls,3);
});
test('folder-only mode requires a new eligible batch, forbids names in decision, resets after pause',()=>{
 const v=fresh({ids:[],folder:true});
 assert.equal(v.startDecision(21000),null);
 assert(v.updateFiles(1,true,23000));assert(!v.updateFiles(1,true,24000));
 assert.deepEqual(JSON.parse(v.startDecision(25000)),{apps:[],foreground:[]});
 v.resolve('{"decision":"wait"}',26000);assert.equal(v.startDecision(440000),null);
 assert(v.updateFiles(2,true,441000));assert(v.startDecision(442000));
 v.pause();v.resume(450000);assert.equal(v.startDecision(600000),null);
});
test('Windows input is an optional activity marker only',()=>{
 const s=fresh({input:true});
 s.consume({op:'focus',id:'chrome'},500);s.consume({op:'period',id:'chrome',active:true},15700);
 const data=s.summarize().apps[0];assert.equal(data.input,'active');assert(!('keyboard' in data));
 assert.throws(()=>fresh({input:true,keyboard:true}));
});
test('file format and destination are pinned to the visible grant',()=>{
 const grant={route:'excel',ticket:'12345678-1234-4234-b234-123456789abc',client:'codex',action:'organize',file:'Instinct-abcdef123456.xlsx',names:['行程.txt']};
 const call=(value=grant,mode='excel')=>C.authorize(reply.observed.model,value,'codex',grant.names,mode);
 assert.equal(call().file,grant.file);
 assert.throws(()=>call({...grant,route:'editor'}));assert.throws(()=>call({...grant,file:'Instinct-abcdef123456.txt'}));
 assert.throws(()=>call({...grant,route:'execute'},'execute'));assert.throws(()=>call(grant,'sheet'));
});
test('All apps arrive from a live allowlisted channel and contribute no titles, paths, positions or text',()=>{
 const s=fresh({all:true,ids:[],keyboard:true,changes:true});
 assert(!s.register('app0','Browser',1));
 assert(!s.register('app1','home/private.txt',1));
 assert(s.register('app1','Reader',2));assert(s.register('app2','Writer',3));
 assert(!s.register('app1','Different',4));assert(!s.register('app4','Reader',5));
 assert(s.consume({op:'focus',id:'app1'},100));
 assert(!s.consume({op:'click',id:'app1',active:true,x:7},15100));
 for(const op of ['click','scroll','period'])assert(s.consume({op,id:'app1',active:true},15200));
 assert(s.consume({op:'change',id:'app1'},15300));
 assert(s.consume({op:'focus',id:'app2'},16000));
 const data=JSON.parse(s.startDecision(22000));
 assert.deepEqual(data.apps.find(a=>a.name==='Reader'),{name:'Reader',opens:0,exits:0,visits:1,seconds:15,changes:1,keyboard:'active',click:'active',scroll:'active'});
 assert.equal(data.apps.find(a=>a.name==='Writer').seconds,6);
 s.resolve('{"decision":"wait"}',26000);
 assert.equal(s.startDecision(510000),null);
 s.pause(520000);assert(!s.register('app3','Paused',521000));s.resume(530000);
 s.switchTo('qoder',531000);assert.deepEqual(s.summarize(),{apps:[],foreground:[]});
 assert(!s.consume({op:'focus',id:'app1'},535000));assert(s.register('app7','Viewer',540000));
 s.close();assert.equal(s.rows.size,0);
});
test('Only recent names and 12 most recent switches are submitted across arbitrary applications',()=>{
 const s=fresh({all:true,ids:[]});
 for(let i=1;i<150;i++){assert(s.register('app'+i,'工具 '+i,i*500));s.consume({op:'focus',id:'app'+i},i*500);}
 const v=JSON.parse(s.startDecision(80000));assert.equal(v.apps.length,16);assert.equal(v.foreground.length,12);
 for(const name of v.foreground)assert(v.apps.some(a=>a.name===name));
 assert(!v.apps.some(a=>a.name==='工具 1'));
});
test('Same-app window operations are opt-in categories, erased on pause and never include geometry',()=>{
 for(const windows of [true,false]){
   const s=fresh({all:true,ids:[],windows});
   assert(s.register('app1','编辑器',1));assert(s.register('app2','工具',2));
   assert(s.consume({op:'focus',id:'app1'},20));
   assert(!s.consume({op:'moveWindow',id:'app2'},21));
   assert(!s.consume({op:'moveWindow',id:'app1',x:42},22));
   for(const op of ['switchWindow','moveWindow','resizeWindow','moveWindow']){
     assert.equal(s.consume({op,id:'app1'},23),windows);
   }
   const first=JSON.parse(s.startDecision(21000)).apps[0];
   assert.deepEqual(first.windowActions,windows?['switchWindow','moveWindow','resizeWindow']:undefined);
   s.pause(22000);assert.deepEqual(s.summarize(),{apps:[],foreground:[]});
   assert(!s.consume({op:'moveWindow',id:'app1'},22500));
   assert(s.resume(23000));assert(s.register('app3','工具',24000));
   assert(s.consume({op:'focus',id:'app3'},25000));
   const next=s.startDecision(45000);assert(!next.includes('编辑器'));assert(!next.includes('windowActions'));
 }
});
test('One layout suggestion binds both applications and the active client',()=>{
 const pair={ticket:'12345678-1234-4234-b234-123456789abc',pair:['资料','笔记'],client:'codex',action:'arrange'};
 const layout=(v=pair)=>C.layout(v,'codex',['资料','笔记','资料']);
 assert.deepEqual(layout().pair,pair.pair);
 for(const bad of [{pair:['资料','资料']},{pair:['资料','新窗口']},{client:'qoder'},{action:'create'},{ticket:'x'},{position:[0,0]}]){
    assert.throws(()=>layout({...pair,...bad}));
 }
});

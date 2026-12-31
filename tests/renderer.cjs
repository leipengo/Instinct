'use strict';
const {chromium}=require('playwright-core'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const work=process.argv[2],proof=process.argv[3];
const ids=['codex','claude','qoder','workbuddy'],names=['Codex','Claude Code','Qoder','WorkBuddy'];
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
 try{
  for(const os of ['windows','mac']){
   const context=await browser.newContext({viewport:{width:434,height:685},locale:'zh-CN',offline:true,deviceScaleFactor:1.5});
   const p=await context.newPage();p.setDefaultTimeout(3600);const errors=[];
   p.on('pageerror',e=>errors.push(e.message));p.on('console',e=>{if(e.type()==='error')errors.push(e.text());});
   p.on('request',r=>{if(!r.url().match(/^(file|data):/))errors.push('external request');});
   const base={type:'init',previous:os==='mac',windowSignals:true,selected:'codex',clients:Object.fromEntries(ids.map(id=>[id,{open:true,cli:true}]))};
   await p.addInitScript(({os,base})=>{
      window.events=[];let tick=1710000000000;Date.now=()=>tick;
      window.advance=t=>{tick+=t;};
      function post(str){
        const m=JSON.parse(str);window.events.push(m);
        if(m.cmd==='ready')queueMicrotask(()=>window.receive(base));
        if(m.cmd==='check'&&!window.hold)queueMicrotask(()=>window.receive({type:'checked',key:m.key,client:m.client,clients:base.clients,status:window.login||'ready'}));
      }
      if(os==='windows'){
        window.chrome.webview={addEventListener:(type,fn)=>{window.receive=data=>fn({data});},postMessage:post};
      }else{window.webkit={messageHandlers:{instinct:{postMessage:post}}};window.receive=data=>window.instinctReceive(data);}
   },{os,base});
   await p.goto(pathToFileURL(path.join(work,os+'.html')).href);
   const click=id=>p.click('#'+id),send=data=>p.evaluate(x=>window.receive(x),data);
   const events=cmd=>p.evaluate(c=>window.events.filter(x=>x.cmd===c),cmd);
   const page=()=>p.getAttribute('body','data-page');
   const text=id=>p.locator('#'+id).innerText();
   const fake=id=>p.evaluate(i=>document.querySelector('#'+i).click(),id);
   const advance=ms=>p.evaluate(ms=>window.advance(ms),ms);
   async function shot(name){
     await p.waitForTimeout(100);
     const height=(await events('size')).at(-1).height;
     await p.setViewportSize({width:434,height});
     await p.waitForTimeout(140);
     assert.deepEqual(errors,[]);
     const overflow=await p.evaluate(()=>{
        const card=document.querySelector('#card');
        return [card.scrollHeight-innerHeight,card.scrollWidth-innerWidth,...[...document.querySelectorAll('button')].filter(b=>b.offsetHeight&&(b.getBoundingClientRect().left<0||b.getBoundingClientRect().right>innerWidth+1||b.scrollWidth>b.clientWidth+1)).map(b=>b.id||b.innerText)];
     });
     assert(overflow[0]<=2&&overflow[1]<=1&&overflow.length===2,JSON.stringify({name,overflow}));
     if(proof)await p.screenshot({path:path.join(proof,os+'-'+name+'.png')});
   }
   assert.equal(await p.locator('input:not([type=checkbox]),textarea,form,#result,#answer,#done,#keep,#files,#folder,[data-min]').count(),0);
   let n=0,client='codex';
   const cycle=async(state,extra={})=>{await send({type:'cycle',lease:++n,client,state,...extra});assert.equal(await page(),'stats');};
   const tick=eligible=>send({type:'tick',lease:n,visible:false,eligible});
   async function sample(){
     for(const [id,label] of [['app1','浏览器'],['app2','笔记']])await send({type:'app',lease:n,id,label});
     for(const [op,id] of [['open','app1'],['focus','app1'],['switchWindow','app1'],['change','app1'],['focus','app2'],['focus','app1']]){
       await send({type:'activity',lease:n,event:{op,id}});
     }
     await advance(21000);
     const count=(await events('request')).length;
     await tick(false);assert.equal((await events('request')).length,count);
     await tick(true);const values=await events('request');
     assert.equal(values.length,count+1);
     const m=values.at(-1);
     assert.equal(m.kind,'decision');assert.equal(m.lease,n);assert.equal(m.client,client);
     const data=JSON.parse(m.text);
     assert.deepEqual(data.foreground,['浏览器','笔记','浏览器']);
     assert.equal(data.apps.length,2);assert(data.apps.every(r=>(os==='mac'?'keyboard':'input') in r));
     return m.key;
   }
   const grant={ticket:'12345678-1234-4234-b234-123456789abc',client:'codex',action:'create',file:'Instinct-abcdef123456.txt',route:'save',names:[]};
   const data={decision:'suggest',activity:'一边看网页，一边记重点',evidence:'在浏览器和笔记间来回切换',task:'做一张来源与重点对照表',action:'create'};
   const offer=(key,scope,lease=n,value=data)=>send({type:'reply',key,scope,lease,text:JSON.stringify(value)});
   if(os==='mac'){
     await shot('upgrade');
     assert(await p.isDisabled('#start')&&await p.isDisabled('#probe'));
     await click('preview');assert.equal(await page(),'offer');await click('dismiss');
     await send({type:'available'});assert(await p.isEnabled('#start'));assert.equal((await events('start')).length,0);
   }
   await shot('home');
   await fake('start');assert.equal((await events('check')).length,0);
   await click('adjust');await shot('adjust');
   for(const [i,id] of ids.entries()){
     if(i)await click('adjust');
     await p.click('[data-client='+id+']');await click('adjustDone');
     await click('preview');assert.equal(await text('recommend'),names[i]);
     await fake('take');assert.equal((await events('example')).length,i);
     await click('take');assert.equal(await page(),'choose');
     assert.deepEqual((await events('example')).at(-1),{cmd:'example',client:id});
   }
   client='workbuddy';
   await p.evaluate(()=>window.login='login');await click('start');
   assert.equal((await events('start')).length,0);assert.equal(await text('intro'),'请先登录');
   await shot('workbuddy-login');await p.evaluate(()=>window.login='ready');
   await click('probe');assert.equal((await events('start')).length,0);
   await click('adjustDone');await click('start');
   const start=(await events('start')).at(-1);
   assert(start.minutes===0&&start.all&&start.client==='workbuddy'&&!start.folder&&start.ids.length===0);
   assert.equal(start.key,(await events('check')).at(-1).key);assert.equal(await page(),'choose');
   await cycle('watch');await shot('resident');
   const first=await sample();
   await click('pause');assert((await events('pause')).at(-1).paused);
   await cycle('paused');
   await offer(first,{...grant,client},n-1);
   assert.equal((await events('offer')).length,0);
   await click('switchButton');await shot('switch');
   await p.click('[data-switch=codex]');assert.equal((await events('change')).at(-1).client,'codex');
   client='codex';await cycle('paused');assert.equal(await text('pause'),'继续');
   await click('pause');await cycle('away');assert(await p.isDisabled('#switchButton'));
   await cycle('watch');const ready=await sample();
   await offer(ready,grant);assert.equal(await page(),'offer');await shot('offer');
   await fake('take');assert.equal((await events('take')).length,0);
   await click('dismiss');assert.equal((await events('dismiss')).at(-1).proposal,ready);
   await cycle('watch');
   assert.equal(await p.locator('#question').textContent(),'');
   const oldKey=await sample();await advance(900000);await cycle('watch');
   await offer(oldKey,grant,n-1);assert.equal(await page(),'stats');
   await send({type:'cycle',lease:n-1,client:'workbuddy',state:'paused'});
   assert.equal(await text('badge'),'Codex');
   const wait=await sample();await send({type:'reply',lease:n,key:wait,text:'{"decision":"wait"}'});
   await advance(310000);await tick(true);
   assert.equal((await events('request')).at(-1).key,wait,'time only must not trigger');
   await send({type:'activity',lease:n,event:{op:'focus',id:'app2'}});await tick(true);
   const k=(await events('request')).at(-1).key;assert.notEqual(k,wait);
   await offer(k,{...grant,client:'qoder'});assert.equal((await events('invalid')).at(-1).lease,n);
   await cycle('paused');await cycle('watch');
   const layout=await sample();
   await offer(layout,{ticket:grant.ticket,action:'arrange',pair:['浏览器','笔记'],client},n,{...data,action:'arrange',task:'把两个窗口并排放好'});
   assert((await text('question')).includes('浏览器'));await shot('pair');
   await click('take');await cycle('watch',{hasFile:true,canUndo:true});await click('undo');await click('reveal');
   assert.equal((await events('undo')).at(-1).lease,n);assert.equal((await events('reveal')).at(-1).lease,n);
   await send({type:'extras',lease:n,hasFile:true,canUndo:false});assert(await p.isHidden('#undo'));
   for(const next of ['workbuddy','qoder','claude','codex']){
     await click('switchButton');await p.click('[data-switch='+next+']');client=next;
     await cycle('watch');
     const key=await sample();await offer(key,{...grant,client});
     assert.equal(await text('recommend'),names[ids.indexOf(client)]);
     await shot(client+'-action');
     const taken=(await events('take')).length;
     await click('take');assert.equal(await page(),'working');await fake('take');
     const entry=(await events('take')).at(-1);
     assert.equal((await events('take')).length,taken+1);
     assert.deepEqual(Object.keys(entry).sort(),['client','cmd','key','proposal','ticket']);
     assert.equal(entry.client,client);assert.equal(entry.ticket,grant.ticket);assert.equal(entry.proposal,key);
     await send({type:'reply',lease:n,key:entry.key,text:'Private result must not render'});
     assert(!(await p.locator('body').innerText()).includes('Private result'));
     if(client==='codex'){await click('cancel');assert.equal((await events('cancel')).at(-1).lease,n);}
     await cycle('watch',{hasFile:true});
   }
   await p.emulateMedia({colorScheme:'dark'});await shot('dark');
   await click('end');const stale=n;await send({type:'reset',lease:++n});
   await send({type:'cycle',lease:stale,client,state:'watch'});
   assert.equal(await page(),'choose');assert.deepEqual(errors,[]);
   console.log('PASS '+os+' renderer, no file prompts or results, visibility, 4 clients, login failure, pause, idle, rotating state, one-time native grant, switch, dismiss, cancel, expiry, undo, stale reply, script-click block and layout.');
   await context.close();
  }
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});

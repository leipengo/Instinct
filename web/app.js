'use strict';
(()=>{
 const {el,click,toast}=Card,C=InstinctCore;
 const mac=document.documentElement.dataset.app==='mac',buttons=q=>[...document.querySelectorAll(q)];
 let previous=false,ready=false,canTrackWindows=false,page='choose',tuning=false,practice=false,clients={},name='codex';
 let session=null,lease=0,latest=0,seq=0,check=null,request=null,grant=null,proposal=0,credential={},mode='off',note='',shown=false;
 const label=()=>C.clients[name];
 function post(cmd,data={}){
   const value=JSON.stringify({cmd,...data});
   if(mac)window.webkit.messageHandlers.instinct.postMessage(value);
   else window.chrome.webview.postMessage(value);
 }
 function resize(){
   if(!ready)return;
   const css=getComputedStyle(el('card'));
   const h=el('top').getBoundingClientRect().height+el(page).getBoundingClientRect().height+
     parseFloat(css.paddingTop)+parseFloat(css.paddingBottom)+parseFloat(css.rowGap)+3;
   post('size',{height:Math.min(700,Math.max(155,Math.ceil(h)))});
 }
 function display(id){
   page=id;Card.show(id,practice?'示例':id==='choose'||id==='offer'?'':label());
   resize();requestAnimationFrame(resize);
 }
 function options(){
   const flags=el('keys').checked;
   return {ids:[],client:name,minutes:0,keyboard:mac&&flags,input:!mac&&flags,changes:el('changes').checked,windows:canTrackWindows&&el('windows').checked,all:true,route:'save',folder:false};
 }
 function defaults(){el('keys').checked=true;el('changes').checked=true;el('windows').checked=canTrackWindows;}
 function setup(){
   for(const b of buttons('[data-client]'))b.setAttribute('aria-pressed',String(b.dataset.client===name));
   const status=!clients[name]?.cli?'missing':credential[name]||'detected';
   const blocked=['login','incompatible','missing'].includes(status);
   const tips={ready:'已登录',login:'请先登录',incompatible:'请更新后再试',unknown:'还没连上',missing:'没有找到',detected:'已找到'};
   el('open').hidden=!clients[name]?.open;el('open').textContent='打开 '+label()+' ↗';
   el('keyLabel').textContent=mac?'打字、点击和滚动':'键盘和鼠标活动';
   el('choose').inert=!!check?.start;
   el('probe').disabled=!!check||previous;
   el('intro').textContent=check?'正在连接…':tips[status];
   el('quickTitle').textContent=blocked?label()+' · '+tips[status]:label()+' · 全天常驻';
   el('quickScope').textContent=blocked?'点这里检查连接或换个 AI':'离开时暂停，回来后自动继续';
   el('homeHero').hidden=el('adjust').hidden=el('go').hidden=tuning;
   el('tune').hidden=el('back').hidden=!tuning;
   el('adjust').setAttribute('aria-expanded',String(tuning));
   el('start').disabled=previous||!ready||!!check;
   el('start').textContent=check?.start?'正在开启…':blocked?'连接 AI':'一键开启';
   el('scope').hidden=tuning;
   const flags=[];
   if(el('keys').checked)flags.push(mac?'打字、点击、滚动':'键鼠操作');
   if(el('changes').checked)flags.push('剪贴板更新');
   if(canTrackWindows&&el('windows').checked)flags.push('窗口切换或调整');
   const service=name==='workbuddy'?'WorkBuddy Code':label();
   const missing=name==='workbuddy'?'连接 WorkBuddy Code 后可全天提醒。也可以先看示例。':'还没连上 '+label()+'。可以换一个 AI，或先看示例。';
   el('scope').textContent=blocked?(status==='login'?'请先登录 '+service+'，或者换一个 AI。':missing):
    service+' 会收到应用名、打开和退出次数、切换顺序与时长。'+(flags.length?flags.join('、')+'只记活动，不读内容。':'不读取内容。')+'每 5 分钟最多判断一次，可能联网并使用额度。';
   el('buddyHint').hidden=name!=='workbuddy';
   el('buddyHint').textContent=name==='workbuddy'?'连接时会请 WorkBuddy Code 回复一次「OK」，可能使用额度。':'';
   el('subnote').textContent=previous?'退出旧版后即可开启':'随时可以暂停或结束';
   if(previous){
     el('quickScope').textContent='可先看新版示例或更换 AI';
     el('scope').textContent='旧版还在运行。请从菜单栏退出旧版 Instinct，再回来开启。标有「新版」的图标请保留。';
     el('start').textContent='等待旧版退出';
   }
   if(page==='choose')resize();
 }
 function closeSwitch(){
   el('switchBody').hidden=true;el('switchButton').setAttribute('aria-expanded','false');el('switchButton').textContent='切换';
 }
 function clear(){
   session?.close();session=null;request=check=grant=null;proposal=lease=0;shown=false;note='';mode='off';
   tuning=false;practice=false;closeSwitch();Card.clear();
   for(const id of ['counts','hint','state'])el(id).textContent='';
   el('actions').hidden=el('reveal').hidden=el('undo').hidden=true;
   el('dismiss').textContent='这次不用';
 }
 function home(){clear();display('choose');setup();}
 function cycle(m){
   if(!ready||!C.own(C.clients,m.client)||!Number.isSafeInteger(m.lease)||m.lease<=latest||!['watch','paused','away'].includes(m.state))return;
   clear();name=m.client;lease=latest=m.lease;seq=Math.max(seq,lease);mode=m.state;
   note=typeof m.note==='string'?m.note:'';
   if(m.clients)clients=m.clients;
   if(mode==='watch'){
     try{session=new C.Session({},options(),Date.now());}
     catch{post('end',{lease});return home();}
   }
   extras(m);stats();display('stats');
 }
 function extras(m){
   el('actions').hidden=!(m.canUndo||m.hasFile);
   el('undo').hidden=!m.canUndo;el('reveal').hidden=!m.hasFile;
 }
 function stats(){
   const paused=mode==='paused',away=mode==='away';
   el('switchNote').textContent='换好后重新开始，不带之前的记录。'+(name!=='workbuddy'&&clients.workbuddy?.cli?'连接 WorkBuddy 会用一次测试来检查登录，可能使用额度。':'');
   el('state').textContent=paused?'已暂停':away?'你离开时已暂停':session?.pending?'正在看看能帮什么忙':'已开启';
   const count=session?[...session.rows.values()].filter(r=>r.visits).length:0;
   el('counts').textContent=paused?'已清空这段时间的记录。':away?'回来后自动继续。':count?'最近使用了 '+count+' 个应用。':'你照常工作就好。';
   el('hint').textContent=check?.switching?'正在连接 '+C.clients[check.client]+'…':note||(paused?'点「继续」才会重新开启。':'有能帮忙的地方，我会再出现。');
   el('pause').textContent=paused?'继续':'暂停';
   el('switchButton').disabled=!!check||away;
   el('pause').disabled=!!check;
   for(const b of buttons('[data-switch]')){
     const id=b.dataset.switch;
     b.disabled=!!check||!clients[id]?.cli||id===name||away;
     b.setAttribute('aria-pressed',String(id===name));b.title=clients[id]?.cli?'':'暂时不能用';
   }
   if(page==='stats')resize();
 }
 function switchTo(client){
   if(check||page!=='stats'||!clients[client]?.cli||client===name||mode==='away')return;
   request=null;session?.pause(Date.now());
   check={key:++seq,switching:true,client,lease};
   stats();post('change',{key:check.key,client,lease});
 }
 function checked(m){
   if(!check||check.switching||m.key!==check.key||m.client!==check.client||page!=='choose'||m.client!==name)return;
   const c=check;check=null;clients=m.clients;
   credential[c.client]=['ready','login','missing','incompatible'].includes(m.status)?m.status:'unknown';
   setup();if(!c.start)return;
   if(c.snapshot!==JSON.stringify(options()))return toast('设置有变化，请重新点一次开启。');
   if(m.status!=='ready'||!clients[name]?.cli){tuning=true;setup();return;}
   check={start:true,key:c.key};setup();
   post('start',{...options(),key:c.key});
 }
 function probe(start){
   if(previous||!ready||page!=='choose'||lease||check)return;
   check={key:++seq,start,client:name,snapshot:JSON.stringify(options())};setup();post('check',{key:check.key,client:name,activate:start});
 }
 function reply(m){
   if(!request||m.key!==request.key||m.lease!==lease||!session||mode!=='watch')return;
   const {sequence}=request;request=null;
   session.resolve(m.error?'':m.text,Date.now());
   if(session.status==='failed'){session.close();post('invalid',{lease});return;}
   if(!session.result){if(shown)stats();return;}
   const value=session.result;
   try{grant=value.action==='arrange'?C.layout(m.scope,name,sequence):C.authorize(value,m.scope,name,[],'save');}
   catch{session.close();post('invalid',{lease});return;}
   proposal=m.key;mode='offer';session.close();session=null;
   for(const id of ['counts','hint','state'])el(id).textContent='';
   Card.fill(value,label());
   if(value.action==='arrange'){
     el('question').textContent='把「'+grant.pair[0]+'」放左边，「'+grant.pair[1]+'」放右边。';
     el('destination').textContent='两边一起看，不用来回切。';
     el('consent').textContent='只移动这两个窗口。5 分钟内可从'+(mac?'菜单栏':'托盘')+'恢复。';
   }else if(name==='workbuddy'){
     el('destination').textContent=clients[name]?.open?'做好后，用 WorkBuddy 打开这份新文档。':'做好后自动打开文档所在位置。';
     el('consent').textContent='只授权这一次，由 WorkBuddy Code 完成，电脑上会保存一份文档。';
   }else if(name==='qoder'){
     el('destination').textContent=clients[name]?.open?'做好后，用 Qoder 打开这份新文档。':'做好后自动打开文档所在位置。';
     el('consent').textContent='仅授权这次，电脑上会保存一份文档。';
   }else if(!clients[name]?.open&&name==='claude'){
     el('destination').textContent='做好后自动打开文档所在位置。';
   }
   display('offer');post('offer',{key:proposal,lease});
 }
 function receive(m){
   if(!m||typeof m.type!=='string')return;
   if(m.type==='init'&&!ready){
     name=C.own(C.clients,m.selected)?m.selected:'codex';clients=m.clients;previous=mac&&m.previous===true;
     el('liveClients').replaceChildren(...Object.entries(C.clients).map(([id,title])=>{
       const b=document.createElement('button');b.textContent=title;b.dataset.switch=id;b.onclick=e=>{if(e.isTrusted)switchTo(id);};return b;
     }));
     canTrackWindows=m.windowSignals===true;el('windowsRow').hidden=!canTrackWindows;
     ready=true;defaults();setup();display('choose');post('loaded');
     const found=Object.keys(C.clients).find(id=>clients[id]?.cli);
     if(!clients[name]?.cli&&found){name=found;post('select',{client:name,auto:true});setup();}
     return;
   }
   if(m.type==='available'&&previous){previous=false;setup();return;}
   if(m.type==='reset'){if(!Number.isSafeInteger(m.lease)||m.lease<latest)return;latest=m.lease;home();return;}
   if(m.type==='cycle'){cycle(m);return;}
   if(m.type==='show'){if(m.clients){clients=m.clients;if(page==='choose')setup();}shown=true;if(page==='stats')stats();display(page);return;}
   if(m.type==='message'){toast(m.text);return;}
   if(m.type==='checked'){checked(m);return;}
   if(!lease||m.lease!==lease)return;
   if(m.type==='extras'){extras(m);if(typeof m.note==='string')note=m.note;if(page==='stats')stats();return;}
   if(m.type==='reply'){reply(m);return;}
   if(!session||mode!=='watch')return;
   if(m.type==='app'){session.register(m.id,m.label,Date.now());return;}
   if(m.type==='activity'){session.consume(m.event,Date.now());return;}
   if(m.type==='tick'){
     shown=m.visible;post('beat',{lease});
     if(m.eligible===true&&!session.paused&&!request&&!check){
       const text=session.startDecision(Date.now());
       if(text){const key=++seq;request={key,sequence:JSON.parse(text).foreground};post('request',{kind:'decision',key,client:name,lease,text});}
     }
     if(shown)stats();
   }
 }
 if(mac)window.instinctReceive=receive;
 else window.chrome.webview.addEventListener('message',e=>receive(e.data));
 for(const b of buttons('[data-client]'))b.onclick=e=>{
   if(!e.isTrusted||!ready||page!=='choose'||lease||check?.start)return;
   check=null;name=b.dataset.client;post('select',{client:name});setup();
 };
 click('open',e=>{if(e.isTrusted)post('open',{client:name});});click('probe',e=>{if(e.isTrusted)probe(false);});
 click('start',event=>{
   if(!event.isTrusted||check||!ready||tuning||page!=='choose')return;
   if(!clients[name]?.cli||['login','incompatible','missing'].includes(credential[name])){tuning=true;setup();return;}
   probe(true);
 });
 click('adjust',()=>{if(!check?.start){tuning=true;setup();}});
 click('adjustDone',()=>{if(!check?.start){tuning=false;setup();}});
 click('defaults',()=>{if(!check?.start){defaults();setup();}});
 for(const id of ['keys','changes','windows'])el(id).addEventListener('change',setup);
 click('preview',()=>{
   if(!ready||page!=='choose'||lease||check?.start)return;
   practice=true;check=null;
   Card.fill(examples[0],label(),true);
   if(name==='workbuddy'){
     el('consent').textContent='会替换剪贴板里的内容。打开 WorkBuddy 后，粘贴并发送。';
     el('takeText').textContent='复制并打开';
   }
   el('dismiss').textContent='返回';display('offer');
 });
 click('switchButton',()=>{
   if(page!=='stats'||check)return;
   if(!el('switchBody').hidden)closeSwitch();
   else{el('switchBody').hidden=false;el('switchButton').setAttribute('aria-expanded','true');el('switchButton').textContent='收起';}
   stats();
 });
 click('pause',event=>{if(event.isTrusted&&page==='stats'&&!check)post('pause',{lease,paused:mode!=='paused'});});
 click('fold',()=>post('quiet',{lease}));click('background',()=>post('quiet',{lease}));
 click('end',()=>post('end',{lease}));
 function dismiss(){
   if(practice)return home();
   if(page==='offer')post('dismiss',{lease,proposal});
 }
 click('dismiss',dismiss);
 click('cancel',()=>{if(page==='working')post('cancel',{lease});});
 click('take',event=>{
   if(!event.isTrusted||page!=='offer'||el('take').disabled)return;
   if(practice){home();post('example',{client:name});return;}
   if(!proposal||!grant||request)return;
   const ticket=grant.ticket,prev=proposal;
   grant=null;proposal=0;el('take').disabled=true;mode='busy';
   el('workingTitle').textContent=label()+' 正在处理';
   el('workingNote').textContent='做好后会自动打开。你可以继续工作。';
   display('working');post('take',{key:++seq,proposal:prev,client:name,ticket});
 });
 click('undo',e=>{if(e.isTrusted&&page==='stats'&&!el('undo').hidden)post('undo',{lease});});
 click('reveal',e=>{if(e.isTrusted&&page==='stats'&&!el('reveal').hidden)post('reveal',{lease});});
 function close(){
   if(page==='choose'&&tuning){tuning=false;setup();return;}
   if(page==='offer')return dismiss();
   if(page==='stats'||page==='working')post('quiet',{lease});
   else post('end',{lease});
 }
 click('close',close);
 el('grip').addEventListener('mousedown',e=>{if(e.button===0)post('drag');});
 document.addEventListener('keydown',e=>{if(e.key==='Escape')close();});
 post('ready');
})();

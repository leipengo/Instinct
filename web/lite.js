'use strict';
(()=>{
 const {el,click,show,toast}=Card;
 const choices={codex:'Codex',claude:'Claude Code',qoder:'Qoder',workbuddy:'WorkBuddy'};
 const preferred=location.hash.slice(1);
 let sample=0,client=Object.hasOwn(choices,preferred)?preferred:'codex',picked=Object.hasOwn(choices,preferred),active=false,busy=false,generation=0;
 const task=()=> '请帮我'+examples[sample].task+'。直接在对话里给出可以使用的文字。无需读取本机数据、打开其他工具或发送消息。';
 function address(){
   const q=encodeURIComponent(task());
   if(client==='codex')return 'codex://threads/new?prompt='+q;
   if(client==='claude')return 'claude-cli://open?q='+q;
   if(client==='qoder')return 'qoder://aicoding.aicoding-deeplink/chat?text='+q+'&mode=ask&isNewChat=true';
   if(client==='workbuddy')return 'workbuddy://home';
   throw Error('Unknown client');
 }
 function menu(on){
   el('liteClient').setAttribute('aria-expanded',String(on));
   el('liteClients').hidden=!on;
 }
 function offer(next=false){
   if(next)sample=(sample+1)%examples.length;
   if(!picked)client=Object.keys(choices).find(k=>choices[k]===examples[sample].client)||'codex';
   ++generation;busy=false;Card.clear();active=true;menu(false);
   el('noLaunch').hidden=true;
   el('liteClient').hidden=false;el('liteName').textContent=choices[client];
   for(const b of document.querySelectorAll('[data-pick]'))b.setAttribute('aria-pressed',String(b.dataset.pick===client));
   Card.fill(examples[sample],choices[client],true);
   if(client==='workbuddy'){
     el('consent').textContent='会替换剪贴板里的内容。打开 WorkBuddy 后，粘贴并发送。';
     el('takeText').textContent='复制并打开';
   }
   show('offer');
 }
 function close(){
   ++generation;active=busy=false;menu(false);Card.clear();el('noLaunch').hidden=true;el('liteClient').hidden=true;
   el('endTitle').textContent='已收起';el('endNote').textContent='需要时再打开。';
   show('ended');
 }
 el('ack').textContent='再看一次';el('restart').hidden=true;
 for(const id of ['dismiss','close'])click(id,close);
 click('replay',()=>offer(true));click('ack',()=>offer());
 click('theme',()=>{const r=document.documentElement;r.dataset.tone=r.dataset.tone==='dark'?'light':'dark';});
 click('liteClient',()=>{if(active)menu(el('liteClients').hidden);});
 for(const b of document.querySelectorAll('[data-pick]'))b.onclick=()=>{
   if(active&&Object.hasOwn(choices,b.dataset.pick)){client=b.dataset.pick;picked=true;offer();}
 };
 click('take',e=>{
   if(!e.isTrusted||!active||busy)return;
   busy=true;menu(false);const id=++generation;
   el('noLaunch').hidden=false;
   el('openNote').textContent='没跳转？请用系统浏览器打开，或复制任务。';
   el('take').disabled=true;
   if(client==='workbuddy'){
     const msg=text=>{if(active&&id===generation)el('openNote').textContent=text;};
     msg('打开 WorkBuddy 后，粘贴这条任务。');
     try{
       navigator.clipboard.writeText(task()).then(()=>msg('已复制。在 WorkBuddy 里粘贴后发送。'),()=>msg('未能自动复制，请点「复制任务」。'));
     }catch{msg('未能自动复制，请点「复制任务」。');}
   }
   // Use only the selected, fixed handler. No automatic send and no guessing whether it opened.
   try{window.location.assign(address());}catch{el('openNote').textContent='没能打开，可以复制任务或换个 AI。';}
   setTimeout(()=>{if(active&&generation===id){busy=false;el('take').disabled=false;}},1400);
 });
 click('copyTask',async e=>{
   if(!e.isTrusted||!active||el('noLaunch').hidden)return;
   try{await navigator.clipboard.writeText(task());toast('已复制这条任务。');}
   catch{el('openNote').textContent=task();const range=document.createRange(),s=window.getSelection();range.selectNodeContents(el('openNote'));s.removeAllRanges();s.addRange(range);toast('请复制已选文字。');}
 });
 window.addEventListener('keydown',e=>{if(e.key==='Escape'){if(!el('liteClients').hidden)menu(false);else close();}});
 offer();
})();

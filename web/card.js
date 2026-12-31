'use strict';
const Card=(()=>{
  const el=id=>document.getElementById(id),root=document.documentElement;
  const color=matchMedia('(prefers-color-scheme: dark)');
  root.dataset.tone=color.matches?'dark':'light';
  color.addEventListener?.('change',e=>root.dataset.tone=e.matches?'dark':'light');
  const click=(id,f)=>el(id).addEventListener('click',f);
  let timer;
  function toast(text){
    clearTimeout(timer);el('toast').textContent=text;el('toast').hidden=false;
    timer=setTimeout(()=>{el('toast').hidden=true;el('toast').textContent='';},3000);
  }
  function show(page,badge=''){
    document.body.dataset.page=page;
    clearTimeout(timer);el('toast').hidden=true;el('toast').textContent='';
    el('badge').textContent=badge;
    for(const n of document.querySelectorAll('.screen'))n.hidden=page!==n.id;
    el('card').scrollTop=0;
  }
  function fill(v,client,demo=false){
    const work=v.activity.replace(/^(?:你)?(?:是不是|是否|好像|似乎|可能)?(?:正在|在)?/u,'').replace(/[？?。！!]+$/u,'').trim();
    const task=v.task.replace(/^(?:我来|我可以|帮你|为你)/u,'').replace(/[。.!！]+$/u,'').trim();
    el('activity').textContent='你是不是正在'+work+'？';
    el('recommend').textContent=client;
    el('question').textContent='帮你'+task+'。';
    el('destination').textContent=demo?'会带上这条示例，打开后由你确认发送。':'点击后交给 '+client+' 执行，完成后自动打开。';
    el('consent').textContent=demo?'只带上这条示例，到 '+client+' 里确认发送。':'只授权这一次。电脑会保存文档，任务和结果也可能保存在 '+client+'。';
    el('destination').hidden=demo;
    el('takeText').textContent=demo?'打开 '+client:'一键授权';
    el('take').disabled=false;
  }
  function clear(){
    for(const id of ['activity','recommend','question','destination','consent','workingTitle','workingNote','endTitle','endNote']){
      const node=el(id);if(node)node.textContent='';
    }
    el('take').disabled=true;
  }
  return {el,click,toast,show,fill,clear};
})();

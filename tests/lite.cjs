'use strict';
const {chromium}=require('playwright-core'),path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url'),examples=require('../web/examples.json'),crypto=require('node:crypto'),os=require('node:os');
const file=path.resolve(process.argv[2]),proof=process.argv[3];
const src=fs.readFileSync(file,'utf8');
const testdir=fs.mkdtempSync(path.join(os.tmpdir(),'instinct-lite-'));
const names=['Codex','Claude Code','Qoder','WorkBuddy'];
const hash=s=>crypto.createHash('sha256').update(s).digest('base64');
const script=src.match(/<script>([\s\S]*?)<\/script>/)[1];
assert(src.includes('script-src \'sha256-'+hash(script)+'\''));
assert(src.includes('connect-src \'none\''));
assert(!/fetch\(|WebSocket|sendBeacon|readText\(|<iframe|download=|<textarea|<input|id="(?:answer|result|choose)"/i.test(src));
// In the routing test only, capture at window.location to avoid launching a real user's client.
const copy=path.join(testdir,'captured.html');
const mock=script.replace('window.location.assign(address())','window.requested.push(address())');
assert.notEqual(script,mock);
fs.writeFileSync(copy,src.replace(script,()=>mock).replace(hash(script),()=>hash(mock)));
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
 try{
 for(const [view,width,height] of [['wide',960,640],['mobile',390,844],['small',320,640]]){
  const c=await browser.newContext({viewport:{width,height},locale:'zh-CN',offline:true,acceptDownloads:false,deviceScaleFactor:1.5});
  const p=await c.newPage();p.setDefaultTimeout(4200);
  const faults=[];
  p.on('pageerror',e=>faults.push(e.message));p.on('console',msg=>{if(msg.type()==='error')faults.push(msg.text());});
  p.on('download',()=>faults.push('download'));p.on('request',r=>{if(!/^(file|data|about):/.test(r.url()))faults.push('network');});
  await p.addInitScript(()=>{
    window.requested=[];window.copied=[];
    Object.defineProperty(navigator,'clipboard',{value:{writeText:async text=>{if(window.rejectCopy)throw Error('unavailable');window.copied.push(text);}}});
  });
  async function inspect(name){
    await p.waitForTimeout(220);
    assert.deepEqual(faults,[]);
    const dims=await p.evaluate(()=>[document.body.scrollWidth,innerWidth,document.querySelector('img').naturalWidth,...[...document.querySelectorAll('button')].filter(b=>b.offsetHeight&&(b.getBoundingClientRect().right>innerWidth+1||b.getBoundingClientRect().left<0||b.scrollWidth>b.clientWidth+2)).map(b=>b.id||b.innerText)]);
    assert(dims[0]<=dims[1]&&dims[2]>0&&dims.length===3,JSON.stringify({view,name,dims}));
    if(name&&proof)await p.screenshot({path:path.join(proof,'lite-'+view+'-'+name+'.png'),fullPage:true});
  }
  const click=id=>p.click('#'+id);
  await p.goto(pathToFileURL(file).href);
  assert.equal(await p.locator('input,textarea,form,#answer,#result,#done,#keep,#folder').count(),0);
  for(let i=0;i<examples.length;++i){
    const sample=examples[i];
    assert.equal(await p.locator('#recommend').innerText(),sample.client);
    assert((await p.locator('#activity').innerText()).includes(sample.activity));
    assert((await p.locator('#question').innerText()).includes(sample.task));
    await inspect(i===0?'first':i===3?'buddy':null);
    if(i===0){
      await click('liteClient');await inspect('picker');await click('liteClient');
      await click('theme');await inspect('dark');await click('theme');
    }
    await click('replay');
  }
  await click('dismiss');assert.equal(await p.getAttribute('body','data-page'),'ended');
  await click('ack');await p.evaluate(()=>document.querySelector('#take').click());assert(await p.isHidden('#noLaunch'));
  assert.deepEqual(await p.evaluate(()=>window.copied),[]);
  await p.goto(pathToFileURL(file).href+'?demo=1#workbuddy');
  assert.equal(await p.locator('#recommend').innerText(),'WorkBuddy');
  assert.deepEqual(await p.evaluate(()=>window.copied),[]);
  await p.goto(pathToFileURL(copy).href);
  for(const [i,id] of ['codex','claude','qoder','workbuddy'].entries()){
    await click('liteClient');await p.click('[data-pick='+id+']');
    assert.equal(await p.locator('#recommend').innerText(),names[i]);
    const before=(await p.evaluate(()=>window.copied)).length;
    assert.equal(before,0);
    await click('take');
    const url=await p.evaluate(()=>window.requested.at(-1));
    const dest=new URL(url);
    assert.equal(dest.protocol,['codex:','claude-cli:','qoder:','workbuddy:'][i]);
    const task='请帮我'+examples[0].task+'。直接在对话里给出可以使用的文字。无需读取本机数据、打开其他工具或发送消息。';
    if(i<3)assert.equal(dest.searchParams.get(['prompt','q','text'][i]),task);
    if(i===0)assert.equal(dest.host+dest.pathname,'threads/new');
    if(i===1)assert.equal(dest.host,'open');
    if(i===2)assert.equal(dest.searchParams.get('isNewChat'),'true');
    if(i===3){assert.equal(url,'workbuddy://home');assert.deepEqual(await p.evaluate(()=>window.copied),[task]);}
    assert.equal(await p.getAttribute('body','data-page'),'offer');assert(await p.isVisible('#noLaunch'));
    assert(await p.isDisabled('#take'));await inspect(i===3?'buddy-open':null);
  }
  await p.evaluate(()=>window.rejectCopy=true);
  await click('copyTask');assert((await p.locator('#openNote').innerText()).includes(examples[0].task));
  await click('close');assert.equal(await p.getAttribute('body','data-page'),'ended');
  assert.deepEqual(faults,[]);
  console.log('PASS Lite '+view+' real offline artifact, 4 examples, 4 captured launch destinations, consent before writing clipboard, no inputs, network, result or download');
  await c.close();
 }
 }finally{await browser.close();fs.rmSync(testdir,{recursive:true,force:true});}
})().catch(err=>{console.error(err);process.exitCode=1;});

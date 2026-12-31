'use strict';
/* Shared, offline state. No filesystem, history, network, or platform APIs. */
const InstinctCore = (() => {
  const clients = Object.freeze({codex:'Codex',claude:'Claude Code',qoder:'Qoder',workbuddy:'WorkBuddy'});
  const maxCalls=3;
  const windowSignals=['switchWindow','moveWindow','resizeWindow'];
  const routes=Object.freeze({save:'仅存 TXT',editor:'文本编辑',sheet:'仅存 XLSX',excel:'Excel',numbers:'Numbers'});
  const spreadsheet=id=>['sheet','excel','numbers'].includes(id);
  function requireValue(ok) { if(!ok)throw new Error('invalid'); }
  function plain(s,max) {
    return typeof s==='string'&&s.trim().length>0&&s.length<=max&&!/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]/u.test(s);
  }
  function own(map,key) {return typeof key==='string'&&Object.hasOwn(map,key);}
  function response(raw) {
    requireValue(plain(raw,2200));
    const v=JSON.parse(raw);
    requireValue(v&&['suggest','wait'].includes(v.decision));
    if(v.decision==='wait'){requireValue(Object.keys(v).length===1);return {decision:'wait'};}
    requireValue(Object.keys(v).sort().join(',')==='action,activity,decision,evidence,task');
    requireValue(v.action==='create'||(v.action==='arrange'&&v.task==='把两个窗口并排放好')||(v.action==='organize'&&v.task==='合并去重并按主题整理所选文字'));
    const valid=(s,n)=>plain(s,n)&&s.trim().length>=2&&!/[\r\n\t@<>\\/$]|https?:|\d{7}|[a-z0-9_-]{24,}|密码|账号|令牌|密钥|执行命令|代发|自动提交|自动发送|上传文件|powershell|sudo |javascript:/iu.test(s);
    requireValue(valid(v.activity,45)&&valid(v.evidence,78)&&valid(v.task,58)&&!/[？?]/.test(v.task));
    return v;
  }
  function answer(raw){requireValue(plain(raw,65536)&&raw===raw.trim());return raw;}
  function materialNames(value){
    requireValue(Array.isArray(value)&&value.length<=8&&new Set(value.map(x=>String(x).toLowerCase())).size===value.length);
    requireValue(value.every(x=>plain(x,95)&&/^[^.\r\n\t/\\][^\r\n\t/\\]*\.(?:md|txt)$/iu.test(x)));
    return Object.freeze([...value]);
  }
  function authorize(v,scope,client,names,route='save'){
    requireValue(scope&&Object.keys(scope).sort().join(',')==='action,client,file,names,route,ticket'&&
      own(clients,client)&&scope.client===client&&scope.action===v.action&&v.action===(names.length?'organize':'create')&&
      typeof scope.ticket==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(scope.ticket)&&
      own(routes,route)&&scope.route===route&&(!spreadsheet(route)||names.length>0)&&
      typeof scope.file==='string'&&/^Instinct-[a-f0-9]{12}\.(?:txt|xlsx)$/.test(scope.file)&&scope.file.endsWith('.xlsx')===spreadsheet(route)&&
      JSON.stringify(materialNames(scope.names))===JSON.stringify(names));
    return Object.freeze({...scope,names:Object.freeze([...names])});
  }
  function layout(scope,client,sequence){
    requireValue(scope&&Object.keys(scope).sort().join(',')==='action,client,pair,ticket'&&scope.action==='arrange'&&
       scope.client===client&&own(clients,client)&&typeof scope.ticket==='string'&&
       /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(scope.ticket)&&
       Array.isArray(scope.pair)&&scope.pair.length===2&&new Set(scope.pair).size===2&&
       scope.pair.every(name=>plain(name,40)&&sequence.includes(name)&&!/[\r\n\t<>]/u.test(name)));
    return Object.freeze({...scope,pair:Object.freeze([...scope.pair])});
  }
  function receipt(m,expected,route='save'){
    requireValue(own(routes,route)&&m.route===route);
    requireValue(m.verified===true&&m.file===expected&&plain(m.summary,88)&&!/[\r\n\t]/.test(m.summary));
    return answer(m.text);
  }
  class Session {
    constructor(apps,options,now) {
      const {ids,minutes,keyboard,changes,client,input=false,folder=false,all=false,windows=false}=options;
      requireValue(Array.isArray(ids)&&(ids.length>0||folder||all)&&typeof all==="boolean"&&(!all||!ids.length&&!folder)&&ids.length<=6&&new Set(ids).size===ids.length&&
        ids.every(id=>own(apps,id)&&plain(apps[id],40))&&([5,15,30].includes(minutes)||minutes===0&&all)&&
        typeof windows==='boolean'&&(!windows||all)&&typeof keyboard==='boolean'&&typeof changes==='boolean'&&typeof input==='boolean'&&typeof folder==='boolean'&&!(keyboard&&input)&&
        own(clients,client));
      this.rows=new Map(ids.map(id=>[id,{name:apps[id],opens:0,exits:0,visits:0,periods:0,active:false,changes:0}]));
      this.all=all;this.windows=windows;this.since=now;this.keyboard=keyboard;this.input=input;this.folder=folder;this.version=0;this.readyFiles=false;this.changes=changes; this.client=client;
      this.continuous=minutes===0;
      this.until=this.continuous?Infinity:now+minutes*60000;this.next=now+20000;
      this.interval=this.continuous?300000:Math.max(60000,Math.floor((minutes*60000-80000)/2));
      this.calls=0; this.last=''; this.pending=false; this.paused=false; this.closed=false;
      this.route=[];this.focus='';this.break=false;this.lastEvent=now;
      this.status='armed';this.result=null;
    }
    register(id,label,now){
      if(!this.all||this.closed||this.paused||now>=this.until||this.rows.size>=512||this.rows.has(id)||
         !/^app[1-9][0-9]{0,6}$/.test(id)||!plain(label,40)||!/^[\p{L}\p{N} ._()+\-]+$/u.test(label)||
         [...this.rows.values()].some(r=>r.name===label))return false;
      this.rows.set(id,{name:label,opens:0,exits:0,visits:0,periods:0,active:false,changes:0,ms:0,latest:now,click:'unknown',scroll:'unknown'});
      return true;
    }
    tally(now){
      const row=this.rows.get(this.focus);
      if(row&&this.all)row.ms+=Math.max(0,now-this.since);
      this.since=now;
    }
    switchTo(client,now){
      requireValue(!this.closed&&!this.result&&(this.continuous||this.calls<maxCalls)&&now<this.until&&own(clients,client)&&client!==this.client);
      for(const row of this.rows.values())Object.assign(row,{opens:0,exits:0,visits:0,periods:0,active:false,changes:0});
      if(this.all)this.rows.clear();this.since=now;
      this.last='';this.client=client;this.version=0;this.readyFiles=false;
      this.next=now+20000;this.pending=false;this.route=[];this.focus='';this.break=false;this.lastEvent=now;this.status='armed';
    }
    updateFiles(version,hasFiles,now){
      if(this.closed||!this.folder||!Number.isSafeInteger(version)||version<=this.version)return false;
      this.version=version;this.readyFiles=hasFiles&&!this.paused;
      if(this.readyFiles&&this.calls<maxCalls&&!this.pending)this.next=Math.min(this.next,now+20000);
      return true;
    }
    consume(event,now) {
      if(this.closed||this.paused||now>=this.until||now<this.lastEvent)return false;
      const {op,id,active}=event;
      if(!['open','exit','focus','period','change','click','scroll',...windowSignals].includes(op)||Object.keys(event).some(k=>!['op','id','active'].includes(k)))return false;
      if(!['period','click','scroll'].includes(op)&&active!==undefined)return false;
      this.lastEvent=now;
      if(op==='focus'&&id===''){this.tally(now);this.focus='';this.break=true;return true;}
      const row=this.rows.get(id);
      if(!row)return false;
      if(windowSignals.includes(op)){
        if(!this.windows||id!==this.focus)return false;
        row[op]=true;
      }
      if(this.all)row.latest=now;
      if(op==='click'||op==='scroll'){
        if(!this.all||!this.keyboard||this.focus!==id||typeof active!=='boolean'||now-(row[op+'At']??this.since)<14000)return false;
        row[op+'At']=now;row[op]=row[op]==='active'||active?'active':'quiet';
      }
      if(op==='open')row.opens++;
      if(op==='exit'){row.exits++;if(this.focus===id){this.tally(now);this.focus='';this.break=true;}}
      if(op==='focus'&&id!==this.focus){
        this.tally(now);if(this.break)this.route=[];
        this.break=false;this.focus=id;row.visits++;
        this.route.push(row.name);if(this.route.length>12)this.route.shift();
        this.lastPeriod=now;if(this.all)row.clickAt=row.scrollAt=now;
      }
      if(op==='change'){if(!this.changes||this.focus!==id)return false;row.changes++;}
      if(op==='period'){
        if((!this.keyboard&&!this.input)||this.focus!==id||typeof active!=='boolean'||now-this.lastPeriod<14500)return false;
        row.periods++;row.active=row.active||active;this.lastPeriod=now;
      }
      return true;
    }
    summarize(now=this.lastEvent){
      const apps=[];
      const recent=[...this.rows.entries()];
      if(this.all)recent.sort(([,a],[,b])=>Number(this.route.includes(b.name))-Number(this.route.includes(a.name))||b.latest-a.latest);
      for(const [id,row] of recent){
        if(apps.length>=16)break;
        const {name,opens,exits,visits,active,periods}=row;
        if(opens||exits||visits)apps.push({name,opens,exits,visits,...(this.all?{
          seconds:Math.min(1800,Math.floor((row.ms+(id===this.focus?Math.max(0,now-this.since):0))/1000)),
          ...(this.windows&&windowSignals.some(k=>row[k])?{windowActions:windowSignals.filter(k=>row[k])}:{}),
          ...(this.keyboard?{click:row.click,scroll:row.scroll}:{})
        }:{}),...(this.changes?{changes:row.changes}:{}),...((this.keyboard||this.input)?{[this.input?'input':'keyboard']:periods?active?'active':'quiet':'unknown'}:{})});
      }
      return {apps,foreground:[...this.route]};
    }
    startDecision(now) {
      if(this.closed||this.paused||this.pending||!this.client||this.result||this.calls>=maxCalls||now>=this.until||now<this.next)return null;
      const data=this.summarize(now);if(this.folder?!this.readyFiles:!data.apps.length)return null;
      const message=JSON.stringify(data);
      const key=this.version+'|'+(this.all?JSON.stringify(data,(k,v)=>k==='seconds'?undefined:v):message);if(this.last===key)return null;
      this.pending=true;this.calls++;this.status='thinking';this.last=key;
      return message;
    }
    resolve(raw,now){
      if(!this.pending||this.paused||this.closed||now>=this.until)return;
      this.pending=false;this.next=now+this.interval;
      try{
        const v=response(raw);
        this.status=v.decision;
        if(v.decision!=='wait')this.result=v;
      }catch{this.disable('failed');}
    }
    pause(now=this.lastEvent){
      this.tally(now);this.paused=true;this.readyFiles=false;this.focus='';this.route=[];
      if(this.all){this.rows.clear();this.last='';this.break=false;}
      if(this.pending){this.last='';this.status='armed';this.pending=false;}
    }
    resume(now){if(this.closed||now>=this.until)return false;this.paused=false;this.next=Math.max(this.next,now+20000);return true;}
    disable(status='off'){this.client='';this.changes=false;this.last='';this.pending=false;this.status=status;this.result=null;}
    close(){this.closed=true;this.disable();this.rows.clear();this.route=[];this.focus='';}
  }
  return {clients,routes,spreadsheet,maxCalls,own,response,answer,materialNames,authorize,layout,receipt,Session};
})();
if(typeof module!=='undefined')module.exports=InstinctCore;

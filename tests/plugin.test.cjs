'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),cp=require('node:child_process');
const base=process.env.INSTINCT_PLUGIN_DIR||path.resolve(__dirname,'../plugin');
const script=path.join(base,'lib','organize.cjs');
const Notes=require(path.join(base,'lib','notes.cjs'));
const temp=()=>fs.mkdtempSync(path.join(os.tmpdir(),'instinct-notes-'));
const names=['集合点.txt','第二份 资料.md'];
const files=['\ufeff北门集合\r\n\r\n带水和面包\r\n=SUM(1,2)\r\n<原文> & 细节 $&','带水和面包\n途中带走垃圾。'];
function fixture(t){
 const cwd=fs.realpathSync(temp());t.after(()=>fs.rmSync(cwd,{force:true,recursive:true}));
 names.forEach((s,i)=>fs.writeFileSync(path.join(cwd,s),files[i]));
 return {cwd,run:(action,format='txt',paths=names,input=null)=>{
   const r=cp.spawnSync(process.execPath,[script,action,format,'--',...paths],{cwd,encoding:'utf8',input:input?JSON.stringify(input):'',timeout:4000});
   assert(r.status===0||r.status===1);return JSON.parse(r.stdout||r.stderr);
 }};
}
const groups=[{title:'出行计划',ids:[1,4,5]},{title:'旅行准备',ids:[2,3]}];
test('Only numbered text returned. New TXT/XLSX, sources, no overwrite',t=>{
 const {run,cwd}=fixture(t);
 for(const format of ['txt','xlsx']){
   const plan=run('inspect',format);
   assert.equal(plan.rows.length,5);assert.equal(JSON.stringify(plan).includes(cwd),false);
   assert(plan.rows.every(r=>Object.keys(r).sort().join(',')==='id,text'));
   assert(!JSON.stringify(plan).includes(names[0]));
   const data={revision:plan.revision,groups};
   const result=run('save',format,names,data);
   assert.equal(result.verified,true);assert.equal(result.output,plan.output);
   const name=path.join(cwd,result.output),bytes=fs.readFileSync(name);
   if(format==='txt'){
     assert.match(bytes.toString(),/带水和面包\n〔材料1·行3，材料2·行1〕/);
     assert(bytes.toString().includes('<原文> & 细节 $&'));
   }else{
     assert.equal(bytes.readUInt16LE(0),0x4b50);assert(bytes.includes(Buffer.from('&lt;原文&gt; &amp; 细节 $&amp;')));
     if(process.env.INSTINCT_PLUGIN_PROOF)fs.copyFileSync(name,process.env.INSTINCT_PLUGIN_PROOF);
   }
   assert.equal(run('save',format,names,data).error,'save');
   assert(fs.readFileSync(name).equals(bytes));
   names.forEach((f,i)=>assert.equal(fs.readFileSync(path.join(cwd,f),'utf8'),files[i]));
 }
});
test('Changed files, wrong revision/format, wrong order and partial groups fail closed',t=>{
 const {run,cwd}=fixture(t),{revision}=run('inspect');
 for(const bad of [[],[{title:'出行',ids:[1]}],[{title:'出行',ids:[1,2,3,4,5,1]}],[{title:'出行',ids:[1,2,3,4,5,6]}],[{title:'出行',ids:[true,2,3,4,5]}],[{title:'bad<script>',ids:[1,2,3,4,5]}],null]){
   assert.equal(run('save','txt',names,{revision,groups:bad}).error,'groups');
 }
 assert.equal(run('save','xlsx',names,{revision,groups}).error,'changed');
 assert.equal(run('save','txt',[...names].reverse(),{revision,groups}).error,'changed');
 fs.writeFileSync(path.join(cwd,names[0]),'新稿');
 assert.equal(run('save','txt',names,{revision,groups}).error,'changed');
 assert.equal(fs.readdirSync(cwd).length,2);
});
test('Hidden names, key material, invalid encoding, links, traversal and unexpected arguments',t=>{
 const {cwd,run}=fixture(t),write=(s,v)=>fs.writeFileSync(path.join(cwd,s),v);
 for(const [n,v] of [['.x.txt','ignored'],['secret.md','password=synthetic_demo'],['binary.txt',Buffer.from([255])],['wrong.zip','file'],['empty.txt','  \t '],['big.txt','x'.repeat(13000)],['lines.md','x\n'.repeat(121)]]){
   write(n,v);const result=run('inspect','txt',[n]);assert(result.error);assert(!JSON.stringify(result).includes('synthetic_demo'));
 }
 if(process.platform!=='win32'){
   fs.symlinkSync(path.join(cwd,names[0]),path.join(cwd,'link.txt'));
   assert.equal(run('inspect','txt',['link.txt']).error,'selection');
   fs.linkSync(path.join(cwd,names[0]),path.join(cwd,'hard.txt'));
   assert.equal(run('inspect','txt',['hard.txt']).error,'selection');
 }
 assert.equal(run('inspect','txt',['../outside.txt']).error,'selection');
 assert.equal(run('save','../bad.txt',names).error,'usage');
 assert.equal(run('inspect','txt',[names[1],names[1]]).error,'selection');
 assert.equal(run('delete').error,'usage');
});
test('Companion status cannot launch arbitrary targets',()=>{
 const helper=path.join(base,'lib','companion.cjs');
 const data=JSON.parse(cp.execFileSync(process.execPath,[helper,'status'],{encoding:'utf8'}));
 assert.deepEqual(Object.keys(data).sort(),['cliCandidates','companion','loginChecked']);assert.equal(data.loginChecked,false);assert.deepEqual(Object.keys(data.cliCandidates).sort(),["claude","codex","qoder","workbuddy"]);
 const r=cp.spawnSync(process.execPath,[helper,'show','untrusted'],{encoding:'utf8'});
 assert.equal(r.status,1);assert.equal(JSON.parse(r.stderr).error,'usage');
});
test('No hidden string interpolation in office XML for arbitrary user text',()=>{
 const values=['$&','$1','__ROWS__','__N__','_x0041_','甲乙🧩'];
 const bytes=Notes.workbook(values.map(s=>['主题',s,'行 1']),require(path.join(base,'lib','book.json')));
 assert(bytes.length>3000);assert(Buffer.from(bytes).includes(Buffer.from('_x005F_x0041_')));
});

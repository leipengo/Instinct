'use strict';
// Two explicit invocations. No model credentials, temp copies, history, or network.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const Notes=require('./notes.cjs'),parts=require('./book.json');
const messages={
  usage:'使用 inspect 或 save，选择 txt 或 xlsx，随后给出 -- 和 1 到 8 个文件名。',
  selection:'仅支持工作目录内明确指定的不同名普通 TXT 或 MD 文件，不允许隐藏文件、链接和上级目录。',
  changed:'材料或目录已发生变化，请核对后重新整理。',
  capacity:'文件合计不得超过 12 KB 或 120 个非空行。',
  format:'请使用包含正文的 UTF-8 纯文本。',
  sensitive:'材料中发现疑似密码或密钥，已在本机停止。',
  groups:'分组必须完整且没有重复编号。',save:'无法独占创建和校验新文件，未覆盖原文件。'
};
function requireValue(ok,why='selection'){if(!ok)throw Error(why);}
function stamp(s){return [s.dev,s.ino,s.size,s.mtimeNs,s.ctimeNs].map(String).join('/');}
function regular(file){
  const s=fs.lstatSync(file,{bigint:true});
  requireValue(s.isFile()&&!s.isSymbolicLink()&&s.nlink===1n&&s.size>0n&&s.size<=12288n);
  return s;
}
function localPaths(names){
  requireValue(names.length>=1&&names.length<=8);
  const cwd=fs.realpathSync.native('.');
  requireValue(!/^[/\\]{2}/.test(cwd));
  const items=names.map(name=>{
    requireValue(name&&!/^[/\\]{2}/.test(name)&&!name.includes('\x00')&&!name.split(/[/\\]/).includes('..'));
    const abs=path.resolve(cwd,name),rel=path.relative(cwd,abs);
    requireValue(rel&&!path.isAbsolute(rel)&&!rel.includes(':')&&!rel.includes('\\..'));
    let full=cwd;
    for(const component of rel.split(path.sep)){
      requireValue(component&&component[0]!=='.'&&!/[\x00-\x1f]/.test(component)&&!/[. ]$/.test(component));
      full=path.join(full,component);
      requireValue(!fs.lstatSync(full).isSymbolicLink());
    }
    requireValue(fs.realpathSync.native(full)===full);
    const s=regular(full);
    return {name:path.basename(full),size:Number(s.size),full,stamp:stamp(s)};
  });
  Notes.validate(items);return items;
}
function read(file){
  const fd=fs.openSync(file.full,fs.constants.O_RDONLY|(fs.constants.O_NOFOLLOW||0)|(fs.constants.O_NONBLOCK||0));
  try{
    const current=()=>requireValue(file.stamp===stamp(fs.fstatSync(fd,{bigint:true}))&&stamp(regular(file.full))===file.stamp,'changed');
    current();
    const b=Buffer.alloc(file.size+1);
    requireValue(fs.readSync(fd,b,0,b.length,0)===file.size,'changed');current();
    return b.subarray(0,file.size);
  }finally{fs.closeSync(fd);}
}
function inspect(format,paths){
  const inputs=localPaths(paths);
  const digest=crypto.createHash('sha256').update(JSON.stringify([format,inputs]));
  for(const file of inputs){file.bytes=read(file);digest.update(file.bytes);}
  const revision=digest.digest('hex'),data=Notes.prepare(inputs);
  return {data,revision,output:'Instinct-'+revision.slice(0,12)+'.'+format,inputs};
}
function publish(name,bytes,inputs){
  for(const f of inputs)requireValue(stamp(regular(f.full))===f.stamp,'changed');
  let handle,expected;
  try{
    handle=fs.openSync(name,'wx+',0o600);
    expected=fs.fstatSync(handle,{bigint:true});
    fs.writeFileSync(handle,bytes);fs.fsyncSync(handle);
    const b=Buffer.alloc(bytes.length+1);
    const meta=fs.lstatSync(name,{bigint:true});
    requireValue(meta.nlink===1n&&meta.dev===expected.dev&&meta.ino===expected.ino&&
      fs.readSync(handle,b,0,b.length,0)===bytes.length&&b.subarray(0,bytes.length).equals(bytes),'save');
  }catch{
    if(expected)try{
      const m=fs.lstatSync(name,{bigint:true});
      if(m.dev===expected.dev&&m.ino===expected.ino)fs.unlinkSync(name);
    }catch{}
    throw Error('save');
  }finally{if(handle!==undefined)fs.closeSync(handle);}
}
async function run(){
  const [action,format,marker,...paths]=process.argv.slice(2);
  requireValue(['inspect','save'].includes(action)&&['txt','xlsx'].includes(format)&&marker==='--','usage');
  let payload;
  if(action==='save'){
    let size=0;const chunks=[];
    for await(const chunk of process.stdin){size+=chunk.length;requireValue(size<=8192,'groups');chunks.push(chunk);}
    try{payload=JSON.parse(new TextDecoder('utf8',{fatal:true}).decode(Buffer.concat(chunks)));}catch{throw Error('groups');}
    requireValue(payload&&Object.keys(payload).sort().join(',')==='groups,revision'&&Array.isArray(payload.groups),'groups');
  }
  const {revision,output,data,inputs}=inspect(format,paths);
  if(action==='inspect')return {revision,output,rows:data.rows.map(({id,text})=>({id,text}))};
  requireValue(payload.revision===revision,'changed');
  const result=Notes.render(data,payload.groups);
  const bytes=format==='txt'?Buffer.from(result.text):Buffer.from(Notes.workbook(result.table,parts));
  publish(output,bytes,inputs);
  return {output,verified:true,summary:result.summary};
}
run().then(r=>console.log(JSON.stringify(r))).catch(e=>{
  const reason=Object.hasOwn(messages,e.message)?e.message:'selection';
  console.error(JSON.stringify({error:reason,message:messages[reason]}));process.exitCode=1;
});

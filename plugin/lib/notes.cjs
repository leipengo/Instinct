'use strict';
// Shared by the offline card and the host plugin. Pure functions, no file access.
const Notes=(()=>{
 function check(ok,why='format'){if(!ok)throw Error(why);}
 const illegal=/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069\ufffe\uffff]/u;
 const sensitive=/-----BEGIN [A-Z ]*PRIVATE KEY|(?:sk-(?:proj-)?|ghp_|Bearer\s+)[a-z0-9_.-]{12,}|(?:password|api[_-]?key|secret|access[_-]?token|密码|密钥|令牌)\s*[=:：]\s*\S+/iu;
 function validate(files){
   check(Array.isArray(files)&&files.length>=1&&files.length<=8,'selection');
   const names=new Set();let sum=0;
   for(const item of files){
     const {name,size}=item;
     check(typeof name==='string'&&name.length<=95&&/^[^.\r\n\t/\\][^\r\n\t/\\]*\.(?:md|txt)$/iu.test(name)&&
       !illegal.test(name)&&!/[\u200b-\u200f\u2028\u2029]/u.test(name)&&!sensitive.test(name)&&!names.has(name.normalize('NFC').toLowerCase()),'selection');
     names.add(name.normalize('NFC').toLowerCase());
     check(Number.isInteger(size)&&size>0&&(sum+=size)<=12288,'capacity');
   }
 }
 function prepare(files){
   validate(files);
   const rows=[],index=new Map();let total=0;
   files.forEach(({name,size,bytes},i)=>{
     check(bytes&&bytes.byteLength===size,'changed');
     let source='';
     try{source=new TextDecoder('utf-8',{fatal:true}).decode(bytes);}catch{throw Error('format');}
     check(!illegal.test(source));
     check(!sensitive.test(source),'sensitive');
     let count=0;
     source.split(/\r\n?|\n/).forEach((line,n)=>{
       const text=line.trim();if(!text)return;
       check(++total<=120,'capacity');count++;
       if(!index.has(text)){
         const entry={id:rows.length+1,text,refs:[],from:[]};
         rows.push(entry);index.set(text,entry);
       }
       const row=index.get(text);
       row.refs.push('材料'+(i+1)+'·行'+(n+1));row.from.push(name+' · 行 '+(n+1));
     });
     check(count>0);
   });
   return {names:files.map(f=>f.name),total,rows};
 }
 function render(data,groups){
   const {names,total,rows}=data;
   const local=groups===undefined;
   if(local)groups=[{title:'整理结果',ids:rows.map(r=>r.id)}];
   check(Array.isArray(groups)&&groups.length>=1&&groups.length<=8,'groups');
   const seen=new Set(),headings=new Set(),out=[],table=[];
   for(const group of groups){
     check(group&&Object.keys(group).sort().join(',')==='ids,title','groups');
     const {title,ids}=group;
     check(typeof title==='string'&&title.length<=22&&title.trim().length>=2&&/^[\p{L}\p{N}、 ]{2,22}$/u.test(title)&&
         !headings.has(title)&&Array.isArray(ids)&&ids.length>0,'groups');
     headings.add(title);out.push('【'+title+'】');
     for(const id of ids){
       check(Number.isSafeInteger(id)&&id>=1&&id<=rows.length&&!seen.has(id),'groups');
       const row=rows[id-1];seen.add(id);
       out.push(row.text,'〔'+row.refs.join('，')+'〕');
       table.push([title,row.text,row.from.join('\n')]);
     }
     out.push('');
   }
   check(seen.size===rows.length,'groups');
   out.push('【来源】',...names.map((n,i)=>'材料'+(i+1)+'　'+n));
   const summary='保留 '+rows.length+' 条 · 合并 '+(total-rows.length)+' 条重复 · '+(local?'按原顺序':groups.length+' 个主题');
   return {text:out.join('\n'),table,summary};
 }
 // Small, uncompressed ZIP with only the six embedded Office XML parts.
 function workbook(table,parts){
   check(table.length>=1&&table.length<=120&&Object.keys(parts).length===6);
   const rows=[['主题','原文','来源与行号'],...table];
   const esc=s=>s.replace(/_(?=[xX][0-9a-fA-F]{4}_)/gu,'_x005F_').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
   const xml=rows.map((r,i)=>{
     const height=i?Math.min(380,30+18*Math.max(Math.floor(r[0].length/13),Math.floor(r[1].length/30),r[2].split('\n').reduce((n,s)=>n+Math.ceil(s.length/20),0)-1)):32;
     return '<row r="'+(i+1)+'" ht="'+height+'" customHeight="1">'+r.map((v,j)=>{
        check(!illegal.test(v)&&v.length<=32767);
        return '<c r="'+'ABC'[j]+(i+1)+'" s="'+(i===0?1:j===0?2:3)+'" t="inlineStr"><is><t xml:space="preserve">'+esc(v)+'</t></is></c>';
     }).join('')+'</row>';
   }).join('');
   const archive=[],index=[],encoder=new TextEncoder();
   const w=n=>[n&255,(n>>>8)&255],d=n=>[...w(n),...w(n>>>16)];
   const names=Object.keys(parts).sort();
   for(const name of names){
     const file=encoder.encode(name);
     const body=encoder.encode(parts[name].replaceAll('__N__',String(rows.length)).replace('__ROWS__',()=>xml));
     let crc=0xffffffff;
     for(const b of body){crc^=b;for(let k=0;k<8;k++)crc=(crc>>>1)^((crc&1)?0xedb88320:0);}
     const fields=[...w(20),...w(0),...w(0),...w(0),...w(33),...d(~crc),...d(body.length),...d(body.length),...w(file.length),...w(0)];
     index.push(...d(0x02014b50),...w(20),...fields,...w(0),...w(0),...w(0),...d(0),...d(archive.length),...file);
     archive.push(...d(0x04034b50),...fields,...file);
     for(const value of body)archive.push(value);
   }
   const offset=archive.length;
   archive.push(...index,...d(0x06054b50),...w(0),...w(0),...w(names.length),...w(names.length),...d(index.length),...d(offset),...w(0));
   return Uint8Array.from(archive);
 }
 return Object.freeze({validate,prepare,render,workbook});
})();
if(typeof module!=='undefined')module.exports=Notes;

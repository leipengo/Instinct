'use strict';
// Only the fixed companion application can be opened. No arbitrary path, URL, arguments or IPC payload.
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const home=os.homedir(),mac=process.platform==='darwin',win=process.platform==='win32';
const programs={
  codex:['codex'],
  claude:['claude'],
  qoder:['qodercli','qoder'],
  workbuddy:['codebuddy','cbc','codebuddy-code']
};
function dirs(){
  const paths=process.env.PATH?.split(path.delimiter)||[];
  return [...new Set([...[
    path.join(home,'.local','bin'),path.join(home,'.qoder','bin'),path.join(home,'.qodercli','bin'),path.join(home,'.codebuddy','bin')
  ],...(mac?[
    '/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS',
    '/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS',
    '/Applications/Codex.app/Contents/Resources','/opt/homebrew/bin','/usr/local/bin'
  ]:[]),...paths])].filter(s=>path.isAbsolute(s)&&!/^[/\\]{2}/.test(s)&&s!==process.cwd()&&!s.includes('node_modules'+path.sep+'.bin'));
}
function candidate(list){
  return dirs().some(dir=>list.some(name=>(win?['.exe','.cmd']:['']).some(ext=>{
    try{const p=path.join(dir,name+ext);fs.accessSync(p,fs.constants.X_OK);return fs.statSync(p).isFile();}catch{return false;}
  })));
}
function bundledBuddy(){
  const roots=mac?['/Applications',path.join(home,'Applications')]:win?[process.env.ProgramFiles,process.env.LOCALAPPDATA,process.env.LOCALAPPDATA&&path.join(process.env.LOCALAPPDATA,'Programs')]:[];
  return roots.filter(Boolean).some(root=>{
    const entry=path.join(root,mac?'WorkBuddy.app/Contents/Resources':'WorkBuddy/resources','app.asar.unpacked/cli/dist/codebuddy-lite-wb.mjs');
    try{return fs.lstatSync(entry).isFile()&&!fs.lstatSync(entry).isSymbolicLink();}catch{return false;}
  });
}
function macInstalled(app){
  try{
    const plist=path.join(app,'Contents/Info.plist');
    if(fs.realpathSync.native(app)!==app||!fs.lstatSync(app).isDirectory())return false;
    const run=(cmd,args)=>cp.execFileSync(cmd,args,{encoding:'utf8',timeout:5000,stdio:['ignore','pipe','ignore'],cwd:'/',env:{PATH:'/usr/bin:/bin'}}).trim();
    if(run('/usr/bin/plutil',['-extract','CFBundleIdentifier','raw','-o','-',plist])!=='app.instinct.tray')return false;
    if(run('/usr/bin/plutil',['-extract','CFBundleShortVersionString','raw','-o','-',plist])!=='0.9.0')return false;
    run('/usr/bin/codesign',['--verify','--strict','--deep',app]);return true;
  }catch{return false;}
}
function windowsInstalled(dir){
  try{
    const files=require('./win-release.json');
    if(!path.isAbsolute(dir)||dir.startsWith('\\\\')||fs.realpathSync.native(dir).toLowerCase()!==dir.toLowerCase())return false;
    for(const name of ['Instinct.exe','Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.WinForms.dll','WebView2Loader.dll']){
      const p=path.join(dir,name),s=fs.lstatSync(p);
      if(!s.isFile()||s.isSymbolicLink()||s.size>4*1024*1024||!files[name]||crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex')!==files[name])return false;
    }
    return true;
  }catch{return false;}
}
function locate(){
  if(mac)return ['/Applications/Instinct.app',path.join(home,'Applications','Instinct.app')].find(macInstalled);
  if(win){
    const roots=[process.env.LOCALAPPDATA&&path.join(process.env.LOCALAPPDATA,'Programs'),process.env.ProgramFiles,path.join(home,'Applications')];
    const dir=roots.filter(Boolean).map(root=>path.join(root,'Instinct')).find(windowsInstalled);
    return dir&&path.join(dir,'Instinct.exe');
  }
}
function run(){
  const mode=process.argv[2];
  if(process.argv.length!==3||!['status','show'].includes(mode))throw Error('usage');
  const app=locate();
  if(mode==='status')return {companion:app?'available':'missing_or_mismatch',cliCandidates:Object.fromEntries(Object.entries(programs).map(([k,n])=>[k,candidate(n)||(k==='workbuddy'&&bundledBuddy())])),loginChecked:false};
  if(!app)throw Error('missing_or_mismatch');
  if(mac)cp.execFileSync('/usr/bin/open',[app],{stdio:'ignore',timeout:8000,cwd:'/',env:{PATH:'/usr/bin:/bin'}});
  else{
    const child=cp.spawn(app,[],{cwd:path.dirname(app),stdio:'ignore',windowsHide:false,detached:true,shell:false});
    child.on('error',()=>{console.error('{"error":"launch_failed"}');process.exitCode=1;});
    child.once('spawn',()=>{child.unref();console.log('{"requested":true}');});
    return;
  }
  return {requested:true};
}
if(require.main===module){
 try{const result=run();if(result)console.log(JSON.stringify(result));}
 catch(e){console.error(JSON.stringify({error:['missing_or_mismatch','usage'].includes(e.message)?e.message:'launch_failed'}));process.exitCode=1;}
}
module.exports={macInstalled,windowsInstalled};

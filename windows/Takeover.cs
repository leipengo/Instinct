using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;
using System.Text.RegularExpressions;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace Instinct {
internal sealed class TakeIssue:Exception {
    internal readonly string Code;
    internal TakeIssue(string code="invalid"){Code=code;}
    internal static void Check(bool ok,string code="invalid"){if(!ok)throw new TakeIssue(code);}
    internal static bool Bad(string text){return Regex.IsMatch(text,@"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]");}
    internal static bool Sensitive(string text){
        return Regex.IsMatch(text,@"(?i)(?:-----BEGIN [A-Z ]*PRIVATE KEY|(?:sk-(?:proj-)?|ghp_|Bearer\s+)[a-z0-9_.-]{12,}|(?:password|api[_-]?key|secret|access[_-]?token|密码|密钥|令牌)\s*[=:：]\s*\S+)");
    }
    internal static readonly Encoding Utf8=new UTF8Encoding(false,true);
}

// Metadata handles have FILE_READ_ATTRIBUTES only. Reject reparse points and
// volumes that could redirect a local selection to an unrelated remote path.
internal static class NativeFiles {
    [StructLayout(LayoutKind.Sequential)]
    struct Info {
        public uint Attributes,CreatedLo,CreatedHi,AccessLo,AccessHi,WriteLo,WriteHi,
            Volume,SizeHi,SizeLo,Links,IndexHi,IndexLo;
    }
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)]
    static extern SafeFileHandle CreateFileW(string name,uint access,uint share,IntPtr security,uint mode,uint flags,IntPtr template);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool GetFileInformationByHandle(SafeFileHandle h,out Info info);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern uint GetFileType(SafeFileHandle h);
    internal static void DirectoryOnly(string folder){
        TakeIssue.Check(Regex.IsMatch(folder,@"^[a-zA-Z]:\\")&&!folder.Substring(2).Contains(":"));
        var drive=new DriveInfo(Path.GetPathRoot(folder));
        TakeIssue.Check(drive.DriveType==DriveType.Fixed||drive.DriveType==DriveType.Removable);
        for(var d=new DirectoryInfo(folder);d!=null;d=d.Parent){
            TakeIssue.Check(d.Exists&&(d.Attributes&FileAttributes.ReparsePoint)==0);
        }
    }
    internal static string FolderId(string path){
        DirectoryOnly(path);
        using(var h=CreateFileW(path,0x80u,7,IntPtr.Zero,3,0x02200000u,IntPtr.Zero)){
            Info info;
            if(h.IsInvalid||!GetFileInformationByHandle(h,out info)||
               (info.Attributes&(uint)(FileAttributes.ReparsePoint|FileAttributes.Directory))!=(uint)FileAttributes.Directory)throw new TakeIssue("changed");
            return string.Join("-",new[]{info.Volume,info.IndexHi,info.IndexLo,info.CreatedHi,info.CreatedLo});
        }
    }
    static SafeFileHandle Open(string path,bool bytes){
        DirectoryOnly(Path.GetDirectoryName(path));
        TakeIssue.Check(!Path.GetFileName(path).Contains(":"));
        // FILE_FLAG_OPEN_REPARSE_POINT. No sharing for concurrent writers or renames.
        SafeFileHandle h=CreateFileW(path,bytes?0x80000000u:0x80u,1,IntPtr.Zero,3,0x00200000u,IntPtr.Zero);
        if(h.IsInvalid){h.Dispose();throw new TakeIssue("changed");}
        return h;
    }
    static string Identity(SafeFileHandle h,out int size){
        Info f;
        if(!GetFileInformationByHandle(h,out f)||GetFileType(h)!=1)throw new TakeIssue("changed");
        const FileAttributes denied=FileAttributes.Directory|FileAttributes.ReparsePoint|FileAttributes.Device|FileAttributes.Offline|FileAttributes.Hidden|FileAttributes.System;
        TakeIssue.Check(((FileAttributes)f.Attributes&denied)==0&&f.Links==1&&f.SizeHi==0&&f.SizeLo<=524288,"changed");
        size=(int)f.SizeLo;
        return string.Join("-",new[]{f.Volume,f.IndexHi,f.IndexLo,f.SizeLo,f.WriteHi,f.WriteLo,f.CreatedHi,f.CreatedLo});
    }
    internal static string Stat(string path,out int size){
        using(var h=Open(path,false))return Identity(h,out size);
    }
    internal static byte[] Read(string path,string stamp,int size){
        using(var h=Open(path,true)){
            int length;
            TakeIssue.Check(Identity(h,out length)==stamp&&length==size,"changed");
            var buf=new byte[size];
            using(var input=new FileStream(h,FileAccess.Read)){
                int read=0,n;
                while(read<size&&(n=input.Read(buf,read,size-read))>0)read+=n;
                TakeIssue.Check(read==size&&input.ReadByte()==-1&&Identity(h,out length)==stamp,"changed");
            }
            return buf;
        }
    }
}

internal sealed class SourceFile {
    internal const int MaxBytes=12288;
    internal readonly string Name;
    readonly string path,version;
    readonly int bytes;
    internal int Size{get{return bytes;}}
    internal bool Same(SourceFile other){return Name==other.Name&&version==other.version;}
    SourceFile(string file){
        path=Path.GetFullPath(file);Name=Path.GetFileName(path);
        TakeIssue.Check(Name.Length<=95&&!Name.StartsWith(".")&&Regex.IsMatch(Name,@"(?i)\.(txt|md)\z")&&
            !Regex.IsMatch(Name,@"[\r\n\t/\\:\u200b-\u200f\u2028\u2029]")&&!TakeIssue.Bad(Name)&&!TakeIssue.Sensitive(Name),"selection");
        version=NativeFiles.Stat(path,out bytes);
        TakeIssue.Check(bytes>0&&bytes<=MaxBytes,"selection");
    }
    internal static SourceFile[] Select(string[] files){
        try{
            TakeIssue.Check(files.Length>0&&files.Length<=8);
            var selected=files.Select(p=>new SourceFile(p)).ToArray();
            TakeIssue.Check(selected.Sum(f=>f.bytes)<=MaxBytes&&selected.Select(f=>f.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count()==selected.Length);
            return selected;
        }catch{throw new TakeIssue("selection");}
    }
    internal void Unchanged(){
        int length;
        try{TakeIssue.Check(NativeFiles.Stat(path,out length)==version&&length==bytes);}
        catch{throw new TakeIssue("changed");}
    }
    internal string Read(){
        byte[] b;
        try{Unchanged();b=NativeFiles.Read(path,version,bytes);Unchanged();}
        catch{throw new TakeIssue("changed");}
        string text;
        try{text=TakeIssue.Utf8.GetString(b);}catch{throw new TakeIssue("format");}
        if(text.StartsWith("\uFEFF",StringComparison.Ordinal))text=text.Substring(1);
        TakeIssue.Check(!TakeIssue.Bad(text),"format");
        TakeIssue.Check(!TakeIssue.Sensitive(text),"sensitive");
        return text;
    }
}

internal sealed class Paragraphs {
    readonly List<string> originals=new List<string>();
    readonly List<List<string>> refs=new List<List<string>>();
    readonly int total;
    internal Paragraphs(SourceFile[] files){
        var index=new Dictionary<string,int>(StringComparer.Ordinal);
        for(int i=0;i<files.Length;i++){
            int count=0;
            string[] lines=files[i].Read().Replace("\r\n","\n").Replace('\r','\n').Split('\n');
            for(int j=0;j<lines.Length;j++){
                var line=lines[j].Trim();
                if(line.Length==0)continue;
                int id;
                if(!index.TryGetValue(line,out id)){
                    id=originals.Count;index.Add(line,id);originals.Add(line);refs.Add(new List<string>());
                }
                refs[id].Add("材料"+(i+1)+"·行"+(j+1));
                count++;total++;TakeIssue.Check(total<=120,"format");
            }
            TakeIssue.Check(count>0,"format");
        }
        TakeIssue.Check(originals.Count>0,"format");
    }
    internal string Payload(){
        var data=Json.Format(originals.Select((text,i)=>new{id=i+1,text}).ToArray());
        TakeIssue.Check(data.Length<=20000&&TakeIssue.Utf8.GetByteCount(data)<=27000,"format");
        return data;
    }
    internal string Render(string reply,out string summary,SourceFile[] files,List<string[]> cells){
        Map raw;
        try{raw=Json.Parse(reply);}catch{throw new TakeIssue();}
        var groups=raw.ContainsKey("groups")?(raw["groups"] as System.Collections.IList)?.Cast<object>().ToArray():null;
        TakeIssue.Check(raw.Count==1&&groups!=null&&groups.Length>=1&&groups.Length<=8);
        var seen=new HashSet<int>();
        var headings=new HashSet<string>(StringComparer.Ordinal);
        var lines=new List<string>();
        foreach(var item in groups){
            var group=item as Map;
            TakeIssue.Check(group!=null&&group.Count==2&&group.ContainsKey("ids"));
            string title=group.S("title");
            var ids=(group["ids"] as System.Collections.IList)?.Cast<object>().ToArray();
            TakeIssue.Check(title.Trim().Length>=2&&Regex.IsMatch(title,@"^[\p{L}\p{N}、 ]{2,22}\z")&&headings.Add(title)&&ids!=null&&ids.Length>0);
            lines.Add("【"+title+"】");
            foreach(var number in ids){
                TakeIssue.Check(number is int);
                int id=(int)number;
                TakeIssue.Check(id>0&&id<=originals.Count&&seen.Add(id));
                var places=refs[id-1].Select(r=>{
                    var pair=r.Split(new[]{"·行"},StringSplitOptions.None);
                    return files[int.Parse(pair[0].Substring(2))-1].Name+" · 行 "+pair[1];
                });
                cells.Add(new[]{title,originals[id-1],string.Join("\n",places)});
                lines.Add(originals[id-1]);lines.Add("〔"+string.Join("，",refs[id-1])+"〕");
            }
            lines.Add("");
        }
        TakeIssue.Check(seen.Count==originals.Count);
        summary="保留 "+originals.Count+" 条 · 合并 "+(total-originals.Count)+" 条重复 · "+groups.Length+" 个主题";
        return string.Join("\n",lines).TrimEnd();
    }
}
internal sealed class Receipt {
    internal readonly string Location,Text,Summary;
    internal string Name{get{return Path.GetFileName(Location);}}
    readonly byte[] bytes;
    Receipt(string path,string text,string summary,byte[] data){bytes=data;Location=path;Text=text;Summary=summary;}
    internal bool Current(){
        try{
            int count;
            var version=NativeFiles.Stat(Location,out count);
            return bytes.Length==count&&NativeFiles.Read(Location,version,count).SequenceEqual(bytes);
        }catch{return false;}
    }
    internal static Receipt Save(string home,string file,string text,string summary,byte[] binary=null){
        try{
            TakeIssue.Check(Regex.IsMatch(file,@"^Instinct-[a-f0-9]{12}\.(txt|xlsx)\z")&&file.EndsWith(".xlsx",StringComparison.Ordinal)==(binary!=null));
            var bytes=binary??TakeIssue.Utf8.GetBytes(text);
            TakeIssue.Check(bytes.Length>0&&bytes.Length<=524288&&TakeIssue.Utf8.GetByteCount(text)<=65536);
            NativeFiles.DirectoryOnly(home);
            string folder=Path.Combine(home,"Instinct");
            Directory.CreateDirectory(folder);
            NativeFiles.DirectoryOnly(folder);
            string path=Path.Combine(folder,file);
            var stage=Path.Combine(folder,".instinct-"+Guid.NewGuid().ToString("N")+".partial");
            bool created=false;
            try{
                using(var stream=new FileStream(stage,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None)){
                    created=true;stream.Write(bytes,0,bytes.Length);stream.Flush(true);stream.Position=0;
                    using(var destination=new MemoryStream()){
                        stream.CopyTo(destination);
                        TakeIssue.Check(destination.ToArray().SequenceEqual(bytes));
                    }
                }
                NativeFiles.DirectoryOnly(folder);
                File.Move(stage,path);created=false;
            }finally{if(created)try{File.Delete(stage);}catch{}}
            var receipt=new Receipt(path,text,summary,bytes);
            TakeIssue.Check(receipt.Current());
            return receipt;
        }catch{throw new TakeIssue("save");}
    }
}
internal sealed class Grant {
    internal readonly string ClientId;
    internal readonly int Key;
    readonly string token=Guid.NewGuid().ToString("D");
    readonly string file,route;
    readonly string action,raw;
    readonly string[] pair;
    internal bool Layout{get{return action=="arrange";}}
    readonly SourceFile[] files;
    readonly long until;
    bool used;
    internal static long Clock{get{return Stopwatch.GetTimestamp();}}
    internal bool Expired{get{return Clock>=until;}}
    internal Grant(string text,int key,string id,SourceFile[] sources,long now,string destination="save",string[] labels=null){
        route=destination;
        bool workbook=route=="sheet"||route=="excel";
        TakeIssue.Check(route=="save"||route=="editor"||workbook&&sources.Length>0);
        file="Instinct-"+Guid.NewGuid().ToString("N").Substring(0,12)+(workbook?".xlsx":".txt");
        var value=Json.Parse(text);
        pair=labels?.ToArray();
        action=pair!=null?"arrange":sources.Length==0?"create":"organize";
        if(Layout)TakeIssue.Check(pair.Length==2&&pair[0]!=pair[1]&&sources.Length==0&&route=="save"&&value.S("task")=="把两个窗口并排放好");
        TakeIssue.Check(key>0&&Client.Ids.Contains(id)&&value.Count==5&&value.S("decision")=="suggest"&&value.S("action")==action&&
            (action!="organize"||value.S("task")=="合并去重并按主题整理所选文字"));
        foreach(string field in new[]{"activity","evidence","task"}){
            var v=value.S(field);
            TakeIssue.Check(v.Length>=2&&v.Length<=78&&!TakeIssue.Bad(v)&&!TakeIssue.Sensitive(v));
        }
        files=sources.ToArray();ClientId=id;Key=key;raw=Json.Format(new{task=value.S("task")});until=now+90*Stopwatch.Frequency;
    }
    internal object PublicView(){if(Layout)return new{client=ClientId,ticket=token,action,pair};return new{client=ClientId,ticket=token,action,file,route,names=files.Select(f=>f.Name).ToArray()};}
    void Claim(Map m,string active,long now){
        TakeIssue.Check(!used&&now<until&&ClientId==active&&m.Count==5&&m.S("cmd")=="take"&&m.S("ticket")==token&&
            m.S("client")==active&&m.I("key")>Key&&m.I("proposal")==Key);
        used=true;
    }
    internal void AcceptLayout(Map m,string active,long now,string[] labels){
        TakeIssue.Check(Layout&&pair.SequenceEqual(labels));Claim(m,active,now);
    }
    internal Job Accept(Map m,string active,long now){
        TakeIssue.Check(!Layout);Claim(m,active,now);
        return new Job(files,file,raw,route);
    }
}
internal sealed class Job {
    internal readonly string Kind,Input,Route;
    readonly string file;
    readonly SourceFile[] files;
    readonly Paragraphs paragraphs;
    bool complete;
    internal Job(SourceFile[] sources,string name,string proposal,string route){
        Route=route;
        files=sources;file=name;
        if(files.Length==0){Kind="write";Input=proposal;}
        else{Kind="organize";paragraphs=new Paragraphs(files);Input=paragraphs.Payload();}
    }
    internal Receipt Finish(string response,string home){
        TakeIssue.Check(!complete);complete=true;
        foreach(var source in files)source.Unchanged();
        byte[] binary=null;string text,summary;
        var cells=new List<string[]>();
        if(paragraphs!=null){
            text=paragraphs.Render(response,out summary,files,cells)+"\n\n【来源】\n"+
                string.Join("\n",files.Select((x,i)=>"材料"+(i+1)+"　"+x.Name));
        }else{
            text=response.Trim();
            TakeIssue.Check(text.Length>0&&text.Length<=10000&&!TakeIssue.Bad(text)&&!TakeIssue.Sensitive(text));
            summary="新建 1 份文本";
        }
        if(file.EndsWith(".xlsx",StringComparison.Ordinal))binary=Workbook.Make(cells);
        return Receipt.Save(home,file,text,summary,binary);
    }
}
}

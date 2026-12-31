using System;
using System.IO;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text.RegularExpressions;

namespace Instinct {
internal sealed class FolderWindow {
    readonly string root;
    readonly string identity;
    readonly Stopwatch watch=Stopwatch.StartNew();
    long previous=-3000;
    Dictionary<string,SourceFile> baseline;
    internal string Name {get{return Path.GetFileName(root);}}
    internal int Revision{get;private set;}
    internal readonly List<Dictionary<string,int>> Activity=new List<Dictionary<string,int>>();
    internal SourceFile[] Current{get;private set;}=new SourceFile[0];
    internal FolderWindow(string directory){
        root=Path.GetFullPath(directory).TrimEnd(Path.DirectorySeparatorChar);
        TakeIssue.Check(Name.Length>0&&!Name.StartsWith(".")&&!Regex.IsMatch(Name,@"[\p{C}\u2028\u2029]"),"selection");
        identity=NativeFiles.FolderId(root);
    }
    Dictionary<string,SourceFile> Snapshot(){
        TakeIssue.Check(identity==NativeFiles.FolderId(root),"changed");
        var state=new Dictionary<string,SourceFile>(StringComparer.Ordinal);
        int count=0;
        foreach(string file in Directory.EnumerateFileSystemEntries(root)){
            if(++count>512)throw new TakeIssue("capacity");
            if(!Regex.IsMatch(file,@"(?i)\.(?:txt|md)\z"))continue;
            SourceFile entry;
            try{entry=SourceFile.Select(new[]{file})[0];}catch(TakeIssue){continue;}
            state.Add(entry.Name,entry);
        }
        TakeIssue.Check(identity==NativeFiles.FolderId(root),"changed");
        return state;
    }
    internal void Begin(){Activity.Clear();baseline=Snapshot();Current=new SourceFile[0];Revision++;previous=-3000;}
    internal void Pause(){Activity.Clear();baseline=null;Current=new SourceFile[0];Revision++;}
    internal bool Refresh(bool force=false){
        long now=watch.ElapsedMilliseconds;
        if(!force&&now-previous<2000)return false;
        previous=now;
        var delta=Snapshot().Values.Where(item=>{
            SourceFile initial;
            return !baseline.TryGetValue(item.Name,out initial)||!initial.Same(item);
        }).OrderBy(f=>f.Name,StringComparer.Ordinal).ToArray();
        TakeIssue.Check(delta.Length<=8&&delta.Sum(f=>f.Size)<=SourceFile.MaxBytes&&
            delta.Select(s=>s.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count()==delta.Length,"capacity");
        if(delta.Length==Current.Length&&delta.Select((x,i)=>x.Same(Current[i])).All(v=>v))return false;
        var prior=Current.ToDictionary(x=>x.Name,StringComparer.Ordinal);
        var changed=delta.Where(x=>!prior.ContainsKey(x.Name)||!prior[x.Name].Same(x)).ToArray();
        int added=changed.Count(x=>!baseline.ContainsKey(x.Name)&&!prior.ContainsKey(x.Name));
        if(changed.Length>0){
            Activity.Add(new Dictionary<string,int>{{"added",added},{"updated",changed.Length-added}});
            if(Activity.Count>8)Activity.RemoveAt(0);
        }
        Current=delta;Revision++;return true;
    }
}
}

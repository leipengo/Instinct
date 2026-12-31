using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;

namespace Instinct {
internal static class Destination {
    static string ApplicationFor(string mode){
        try{
            var locations=new List<string>();
            if(mode=="editor")locations.Add(Path.Combine(Environment.SystemDirectory,"notepad.exe"));
            if(mode=="excel"){
                foreach(var root in new[]{Environment.SpecialFolder.ProgramFiles,Environment.SpecialFolder.ProgramFilesX86}){
                    string baseDir=Environment.GetFolderPath(root);
                    if(string.IsNullOrWhiteSpace(baseDir))continue;
                    foreach(string folder in new[]{@"Microsoft Office\root\Office16",@"Microsoft Office\Office16"})
                        locations.Add(Path.Combine(baseDir,folder,"EXCEL.EXE"));
                }
            }
            foreach(string p in locations){
                if(File.Exists(p)&&(File.GetAttributes(p)&FileAttributes.ReparsePoint)==0)return p;
            }
        }catch{}
        return null;
    }
    internal static string[] Options(){
        return new[]{"save","editor","sheet","excel"}.Where(x=>x=="save"||x=="sheet"||ApplicationFor(x)!=null).ToArray();
    }
    internal static bool Open(Receipt receipt,string mode){
        try{
            var app=ApplicationFor(mode);
            if(app==null||!receipt.Current()||!receipt.Location.EndsWith(mode=="editor"?".txt":".xlsx",StringComparison.Ordinal))return false;
            using(var proc=Process.Start(new ProcessStartInfo(app,"\""+receipt.Location+"\""){
                UseShellExecute=false,WorkingDirectory=Path.GetDirectoryName(app)}))return proc!=null;
        }catch{return false;}
    }
}
}

using System;
using System.IO;
using System.Diagnostics;
namespace Instinct {
internal static class Handoff {
    internal const string Sample="请帮我做一份摘录模板，把来源、重点和备注分开放。直接在对话里给出可以使用的文字。无需读取本机数据、打开其他工具或发送消息。";
    internal static string Example(string id){
        var q=Uri.EscapeDataString(Sample);
        switch(id){
            case "codex":return "codex://threads/new?prompt="+q;
            case "claude":return "claude-cli://open?q="+q;
            case "qoder":return "qoder://aicoding.aicoding-deeplink/chat?text="+q+"&mode=ask&isNewChat=true";
            case "workbuddy":return "workbuddy://home";
            default:return null;
        }
    }
    internal static string ThreadLink(string value){
        Guid key;
        return Guid.TryParseExact(value,"D",out key)&&string.Equals(value,key.ToString("D"),StringComparison.OrdinalIgnoreCase)?"codex://threads/"+key.ToString("D"):null;
    }
    static bool Open(string protocol){
        if(string.IsNullOrEmpty(protocol))return false;
        try{Process.Start(new ProcessStartInfo(protocol){UseShellExecute=true,ErrorDialog=false});return true;}catch{return false;}
    }
    internal static bool Preview(string id){return Open(Example(id));}
    internal static bool Front(string id,Receipt output=null){
        try{
            string app=Client.Desktop(id);
            if(app==null)return false;
            string args="";
            if(output!=null){
                if((id!="qoder"&&id!="workbuddy")||!output.Current()||!output.Location.EndsWith(".txt")||output.Location.Contains("\""))return false;
                args="\""+output.Location+"\"";
            }
            using(var process=Process.Start(new ProcessStartInfo(app,args){UseShellExecute=false,WorkingDirectory=Path.GetDirectoryName(app)}))return process!=null;
        }catch{return false;}
    }
    internal static bool Codex(string value){return Open(ThreadLink(value));}
    internal static bool Locate(Receipt result){
        try{
            if(!result.Current()||result.Location.Contains("\""))return false;
            var explorer=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe");
            using(var process=Process.Start(new ProcessStartInfo(explorer,"/select,\""+result.Location+"\""){UseShellExecute=false}))return process!=null;
        }catch{return false;}
    }
}
}

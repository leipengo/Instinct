using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Globalization;
namespace Instinct {
internal static class Workbook {
    internal static byte[] Make(List<string[]> data){
        TakeIssue.Check(data.Count>=1&&data.Count<=120&&data.All(row=>row.Length==3),"format");
        var table=new List<string[]>{new[]{"主题","原文","来源与行号"}};
        table.AddRange(data);
        var cells=new StringBuilder();
        for(int i=0;i<table.Count;i++){
            var row=table[i];
            int height=i==0?32:Math.Min(380,30+18*Math.Max(row[0].Length/13,Math.Max(row[1].Length/30,row[2].Split('\n').Sum(x=>(x.Length+19)/20)-1)));
            cells.AppendFormat(CultureInfo.InvariantCulture,"<row r=\"{0}\" ht=\"{1}\" customHeight=\"1\">",i+1,height);
            for(int j=0;j<3;j++){
                TakeIssue.Check(!Regex.IsMatch(row[j],@"[\uFFFE\uFFFF]")&&row[j].Length<=32767,"format");
                string escaped=Regex.Replace(row[j],@"_(?=[xX][0-9a-fA-F]{4}_)","_x005F_").Replace("&","&amp;").Replace("<","&lt;").Replace(">","&gt;");
                int style=i==0?1:j==0?2:3;
                cells.AppendFormat(CultureInfo.InvariantCulture,"<c r=\"{0}{1}\" s=\"{2}\" t=\"inlineStr\"><is><t xml:space=\"preserve\">{3}</t></is></c>","ABC"[j],i+1,style,escaped);
            }
            cells.Append("</row>");
        }
        var parts=Json.Parse(Json.Resource("book.json"));
        TakeIssue.Check(parts.Count==6,"save");
        using(var buffer=new MemoryStream()){
            using(var zip=new ZipArchive(buffer,ZipArchiveMode.Create,true)){
                foreach(string name in parts.Keys.OrderBy(n=>n,StringComparer.Ordinal)){
                    byte[] bytes=TakeIssue.Utf8.GetBytes(parts.S(name).Replace("__N__",table.Count.ToString(CultureInfo.InvariantCulture)).Replace("__ROWS__",cells.ToString()));
                    using(var entry=zip.CreateEntry(name,CompressionLevel.Optimal).Open())entry.Write(bytes,0,bytes.Length);
                }
            }
            return buffer.ToArray();
        }
    }
}
}

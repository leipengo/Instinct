using System;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Instinct {
[StructLayout(LayoutKind.Sequential)]
internal struct Box {
    public int left,top,right,bottom;
    internal Box(int x,int y,int width,int height){left=x;top=y;right=x+width;bottom=y+height;}
    internal int Width{get{return right-left;}}
    internal int Height{get{return bottom-top;}}
    internal bool Intersects(Box b){return left<b.right&&right>b.left&&top<b.bottom&&bottom>b.top;}
    internal bool Same(Box b){return left==b.left&&top==b.top&&right==b.right&&bottom==b.bottom;}
    internal bool Close(Box b){return Math.Abs(left-b.left)<=2&&Math.Abs(right-b.right)<=2&&Math.Abs(top-b.top)<=2&&Math.Abs(bottom-b.bottom)<=2;}
}
internal interface ITarget {
    Box Area{get;}
    Box? Read();
    bool Set(Box target,Box expected);
}
internal sealed class PairTarget:ITarget {
    [StructLayout(LayoutKind.Sequential)]
    struct MonitorInfo {public int size;public Box monitor;public Box work;public uint flags;}
    delegate bool Visitor(IntPtr w,IntPtr arg);
    [DllImport("user32.dll")]static extern bool EnumWindows(Visitor fn,IntPtr arg);
    [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr w,out int id);
    [DllImport("user32.dll")]static extern IntPtr GetWindow(IntPtr w,uint cmd);
    [DllImport("user32.dll")]static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")]static extern bool IsZoomed(IntPtr w);
    [DllImport("user32.dll")]static extern bool IsIconic(IntPtr w);
    [DllImport("user32.dll")]static extern bool IsHungAppWindow(IntPtr w);
    [DllImport("user32.dll")]static extern bool IsWindowEnabled(IntPtr w);
    [DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr w,int attribute,out int value,int size);
    [DllImport("user32.dll",EntryPoint="GetWindowLongPtrW")]static extern IntPtr GetWindowLongPtr(IntPtr w,int index);
    [DllImport("user32.dll")]static extern IntPtr MonitorFromWindow(IntPtr w,uint flags);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern bool GetMonitorInfo(IntPtr monitor,ref MonitorInfo info);
    [DllImport("user32.dll")]static extern bool GetWindowRect(IntPtr w,out Box area);
    [DllImport("user32.dll")]static extern bool SetWindowPos(IntPtr w,IntPtr after,int x,int y,int width,int height,uint flags);
    readonly int pid;
    readonly long started;
    readonly IntPtr hwnd;
    readonly Box area;
    public Box Area{get{return area;}}
    static IntPtr Find(int id){
        var list=new List<IntPtr>();
        if(!EnumWindows((w,arg)=>{
            int p,cloaked;GetWindowThreadProcessId(w,out p);
            if(id!=p||!IsWindowVisible(w)||GetWindow(w,4)!=IntPtr.Zero)return true;
            if(DwmGetWindowAttribute(w,14,out cloaked,4)!=0||cloaked!=0)return true;
            if((GetWindowLongPtr(w,-20).ToInt64()&0x80)!=0)return true;
            list.Add(w);return true;
        },IntPtr.Zero)||list.Count!=1)return IntPtr.Zero;
        var h=list[0];
        if(IsZoomed(h)||IsIconic(h)||!IsWindowEnabled(h)||IsHungAppWindow(h)||(GetWindowLongPtr(h,-16).ToInt64()&0x00040000)==0)return IntPtr.Zero;
        return h;
    }
    static Box Work(IntPtr h){
        var info=new MonitorInfo{size=Marshal.SizeOf(typeof(MonitorInfo))};IntPtr monitor=MonitorFromWindow(h,0);
        if(monitor==IntPtr.Zero||!GetMonitorInfo(monitor,ref info))throw new InvalidOperationException();
        return info.work;
    }
    internal PairTarget(int id,string executable){
        if(id<=0||id==Process.GetCurrentProcess().Id)throw new InvalidOperationException();
        using(var proc=Process.GetProcessById(id)){
            if(!string.Equals(proc.ProcessName,executable,StringComparison.OrdinalIgnoreCase))throw new InvalidOperationException();
            pid=id;started=proc.StartTime.ToUniversalTime().Ticks;
            hwnd=Find(pid);
            if(hwnd==IntPtr.Zero||proc.MainWindowHandle!=hwnd)throw new InvalidOperationException();
            area=Work(hwnd);
        }
    }
    public Box? Read(){
        try{
            using(var proc=Process.GetProcessById(pid)){
                Box b;if(proc.StartTime.ToUniversalTime().Ticks!=started||proc.MainWindowHandle!=hwnd||Find(pid)!=hwnd||
                    !Work(hwnd).Same(area)||!GetWindowRect(hwnd,out b)||b.Width<=0||b.Height<=0)return null;
                if(b.left<area.left-24||b.top<area.top-24||b.right>area.right+24||b.bottom>area.bottom+24)return null;
                return b;
            }
        }catch{return null;}
    }
    public bool Set(Box target,Box expected){
        if(Read()?.Same(expected)!=true||!SetWindowPos(hwnd,IntPtr.Zero,target.left,target.top,target.Width,target.Height,0x0004|0x0010|0x0200))return false;
        var now=Read();return now.HasValue&&now.Value.Close(target);
    }
}
internal sealed class WindowPair {
    internal readonly string[] Labels;
    readonly ITarget[] targets;
    readonly Box[] initial,desired;
    Box[] moved;
    bool used;
    internal WindowPair(string[] names,ITarget left,ITarget right){
        TakeIssue.Check(names.Length==2&&names[0]!=names[1]&&!names.Any(x=>x.StartsWith("其他应用 "))&&left.Area.Same(right.Area));
        Labels=names.ToArray();targets=new[]{left,right};
        initial=targets.Select(t=>t.Read().Value).ToArray();
        var work=left.Area;
        TakeIssue.Check(work.Width>=960&&work.Height>=560&&initial[0].Intersects(initial[1]));
        int width=(work.Width-24)/2;
        desired=new[]{new Box(work.left+8,work.top+8,width,work.Height-16),new Box(work.left+16+width,work.top+8,width,work.Height-16)};
    }
    internal static WindowPair TryGet(Tuple<string,int,string>[] recent,string[] sequence){
        try{
            if(recent.Length!=2||recent[0].Item2==recent[1].Item2||recent.Any(x=>!sequence.Contains(x.Item1)))return null;
            return new WindowPair(recent.Select(x=>x.Item1).ToArray(),new PairTarget(recent[0].Item2,recent[0].Item3),new PairTarget(recent[1].Item2,recent[1].Item3));
        }catch{return null;}
    }
    bool Matches(Box[] positions){return positions!=null&&Enumerable.Range(0,2).All(i=>targets[i].Read()?.Same(positions[i])==true);}
    internal bool Ready{get{return !used&&Matches(initial);}}
    Box[] Apply(Box[] positions,Box[] back,bool separate=false){
        if(!Matches(back))return null;
        var written=new List<Box>();
        Action rollback=()=>{
            for(int j=written.Count-1;j>=0;j--)targets[j].Set(back[j],written[j]);
        };
        for(int i=0;i<2;i++){
            if(targets[i].Read()?.Same(back[i])!=true){rollback();return null;}
            bool success=targets[i].Set(positions[i],back[i]);
            Box? current=targets[i].Read();
            if(!current.HasValue||!current.Value.Close(positions[i])){rollback();return null;}
            written.Add(current.Value);
            if(!success){rollback();return null;}
        }
        var complete=written.ToArray();
        if(!Matches(complete)||(separate&&complete[0].Intersects(complete[1]))){rollback();return null;}
        return complete;
    }
    internal bool Arrange(){
        if(!Ready)return false;used=true;
        moved=Apply(desired,initial,true);
        return moved!=null;
    }
    internal bool Restore(){
        if(moved==null)return false;
        var last=moved;moved=null;
        return Apply(initial,last)!=null;
    }
}
}

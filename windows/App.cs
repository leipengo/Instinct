using System;
using System.IO;
using System.Drawing;
using System.Security;
using System.Reflection;
using System.Linq;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.Text.RegularExpressions;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Collections.Generic;
using Microsoft.Win32;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Map=System.Collections.Generic.Dictionary<string,object>;
using Timer=System.Windows.Forms.Timer;
[assembly:AssemblyTitle("Instinct")]
[assembly:AssemblyProduct("Instinct")]
[assembly:AssemblyCompany("Bravo Lei")]
[assembly:AssemblyCopyright("Copyright © 2026 Bravo Lei. MIT License.")]
[assembly:AssemblyVersion("0.9.0.0")]
namespace Instinct {
sealed class Bubble:Form {
    [DllImport("user32.dll")]static extern bool ReleaseCapture();
    [DllImport("user32.dll")]static extern IntPtr SendMessage(IntPtr h,int message,IntPtr w,IntPtr l);
    [DllImport("user32.dll")]static extern bool SetProcessDpiAwarenessContext(IntPtr h);
    [DllImport("dwmapi.dll")]static extern int DwmSetWindowAttribute(IntPtr h,int attr,ref int value,int len);
    [DllImport("dwmapi.dll")]static extern int DwmExtendFrameIntoClientArea(IntPtr h,ref Margins value);
    [StructLayout(LayoutKind.Sequential)]struct Margins {public int left,right,top,bottom;}
    readonly WebView2 view=new WebView2();
    readonly NotifyIcon tray=new NotifyIcon();
    readonly Timer clock=new Timer{Interval=1000};
    readonly string pref=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Instinct","selected.txt");
    readonly string profile=Path.Combine(Path.GetTempPath(),"Instinct-view-"+Guid.NewGuid().ToString("N"));
    string selected="codex",scene="choose";
    CancellationTokenSource probing;
    Grant grant;
    WindowPair pair;
    Receipt receipt;
    readonly Resident resident=new Resident();
    readonly WinSignals signals=new WinSignals();
    bool ready,quitting,silent,loaded;
    bool unlocked{get{return resident.Unlocked;}}
    static double Now{get{return (double)Stopwatch.GetTimestamp()/Stopwatch.Frequency;}}
    string notice="";
    WindowPair undoPair;
    double undoUntil,busySince;
    Activity observation;
    CancellationTokenSource pending;
    [STAThread]
    static void Main(){
        bool first;
        using(var mutex=new Mutex(true,@"Local\Instinct.06.Tray",out first)){
            if(!first){
                try{using(var signal=EventWaitHandle.OpenExisting(@"Local\Instinct.Reveal.09"))signal.Set();}
                catch(WaitHandleCannotBeOpenedException){MessageBox.Show("另一个版本正在运行。请在托盘退出旧版，再打开新版。","Instinct",MessageBoxButtons.OK,MessageBoxIcon.Information);}
                catch{}
                return;
            }
            try{SetProcessDpiAwarenessContext(new IntPtr(-4));}catch{}
            Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
            try{
                CoreWebView2Environment.SetLoaderDllFolderPath(AppDomain.CurrentDomain.BaseDirectory);
                using(var signal=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\Instinct.Reveal.09"))
                using(var app=new Bubble()){
                    var listener=ThreadPool.RegisterWaitForSingleObject(signal,(state,timeout)=>{
                        if(!timeout)try{app.OnUI(app.Reveal);}catch{}
                    },null,Timeout.Infinite,false);
                    try{Application.Run(app);}finally{listener.Unregister(null);}
                }
            }catch{
                MessageBox.Show("无法打开 Instinct。请先完整解压，再打开。如果仍然不行，请更新 Microsoft Edge。","Instinct",MessageBoxButtons.OK,MessageBoxIcon.Information);
            }
            GC.KeepAlive(mutex);
        }
    }
    protected override bool ShowWithoutActivation{get{return silent;}}
    Bubble(){
        Text="Instinct";FormBorderStyle=FormBorderStyle.None;StartPosition=FormStartPosition.Manual;
        AutoScaleMode=AutoScaleMode.None;ShowInTaskbar=false;TopMost=true;
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        ClientSize=new Size(434,600);BackColor=Color.FromArgb(240,242,255);
        Opacity=0;
        view.Dock=DockStyle.Fill;view.AllowExternalDrop=false;Controls.Add(view);
        try{if(File.Exists(pref)&&new FileInfo(pref).Length<32){
            string name=File.ReadAllText(pref);if(Client.Ids.Contains(name))selected=name;
        }}catch{}
        tray.Icon=Icon;tray.Visible=true;tray.MouseClick+=(s,e)=>{if(e.Button==MouseButtons.Left)Reveal();};
        MenuForScene();
        SystemEvents.SessionSwitch+=SwitchSession;SystemEvents.PowerModeChanged+=Power;
        clock.Tick+=(s,e)=>{try{Tick();}catch{ResetAll();}};
        Shown+=async(s,e)=>await Initialize();
    }
    async Task Initialize(){
        try{
            var env=await CoreWebView2Environment.CreateAsync(null,profile);
            var options=env.CreateCoreWebView2ControllerOptions();
            options.IsInPrivateModeEnabled=true;
            await view.EnsureCoreWebView2Async(env,options);
            var core=view.CoreWebView2;
            var settings=core.Settings;
            settings.AreDefaultContextMenusEnabled=false;settings.AreDevToolsEnabled=false;
            settings.IsGeneralAutofillEnabled=false;settings.IsPasswordAutosaveEnabled=false;
            settings.IsZoomControlEnabled=false;settings.IsPinchZoomEnabled=false;settings.IsStatusBarEnabled=false;
            settings.AreHostObjectsAllowed=false;settings.AreDefaultScriptDialogsEnabled=false;
            settings.AreBrowserAcceleratorKeysEnabled=false;settings.IsWebMessageEnabled=true;
            core.NewWindowRequested+=(s,e)=>e.Handled=true;
            core.PermissionRequested+=(s,e)=>e.State=CoreWebView2PermissionState.Deny;
            core.DownloadStarting+=(s,e)=>e.Cancel=true;
            core.ProcessFailed+=(s,e)=>{if(!quitting)QuitApp();};
            bool initial=true;
            core.NavigationStarting+=(s,e)=>{
                if(initial&&(e.Uri=="about:blank"||e.Uri.StartsWith("data:text/html",StringComparison.OrdinalIgnoreCase)))initial=false;
                else e.Cancel=true;
            };
            core.WebMessageReceived+=(s,e)=>{
                try{
                    if(e.Source!="about:blank"||!unlocked)return;
                    var text=e.TryGetWebMessageAsString();
                    if(text.Length<=30000)Receive(Json.Parse(text));
                }catch{ResetAll();}
            };
            ApplyGlass();
            ResizeSurface(590,true);
            core.NavigateToString(Json.Resource("card.html"));
            await Task.Delay(9500);
            if(!ready&&!quitting)throw new InvalidOperationException();
        }catch{
            if(!quitting){
                MessageBox.Show("无法打开提示卡。请确认文件都已解压，并更新 Microsoft Edge。","Instinct",MessageBoxButtons.OK,MessageBoxIcon.Information);
                QuitApp();
            }
        }
    }
    void ApplyGlass(){
        try{
            int corners=2,material=3;
            DwmSetWindowAttribute(Handle,33,ref corners,4);
            if(DwmSetWindowAttribute(Handle,38,ref material,4)==0){
                var margins=new Margins{left=-1,right=-1,top=-1,bottom=-1};
                if(DwmExtendFrameIntoClientArea(Handle,ref margins)==0)view.DefaultBackgroundColor=Color.Transparent;
            }
        }catch{}
    }
    void ResizeSurface(int height,bool initial=false){
        if(height<155||height>700)return;
        var area=initial?Screen.FromPoint(Cursor.Position).WorkingArea:Screen.FromControl(this).WorkingArea;
        double factor=DeviceDpi/96.0;
        var sz=new Size(Math.Min((int)Math.Ceiling(434*factor),area.Width-14),Math.Min((int)Math.Ceiling(height*factor),area.Height-20));
        int x=initial?area.Right-sz.Width-18:Math.Max(area.X,Math.Min(Left,area.Right-sz.Width));
        int y=Math.Max(area.Y+6,Math.Min(initial?area.Bottom-18:Bottom,area.Bottom)-sz.Height);
        Bounds=new Rectangle(new Point(x,y),sz);
    }
    void MenuForScene(){
        string hint=scene=="watch"?"已开启":scene=="paused"?"已暂停":scene=="offer"?"有建议":scene=="busy"?"处理中":scene=="away"?"已暂歇":scene=="switching"?"连接中":"开始使用";
        tray.Text="Instinct · "+hint;
        var menu=new ContextMenuStrip();
        menu.Items.Add("Instinct · "+hint,null,(s,e)=>Reveal());
        if(scene=="busy")menu.Items.Add("停止这次",null,(s,e)=>CancelOnce());
        if(scene=="offer")menu.Items.Add("这次不用",null,(s,e)=>Dismiss());
        if(resident.Enabled&&scene!="switching")menu.Items.Add(resident.Manual?"继续":"暂停",null,(s,e)=>Pause(!resident.Manual));
        if(undoPair!=null)menu.Items.Add("恢复窗口原位",null,(s,e)=>Undo());
        if(receipt!=null)menu.Items.Add("查看上次的文件",null,(s,e)=>FindFile());
        if(resident.Enabled)menu.Items.Add("结束常驻",null,(s,e)=>ResetAll());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("退出 Instinct",null,(s,e)=>QuitApp());
        var old=tray.ContextMenuStrip;tray.ContextMenuStrip=menu;
        if(old!=null&&IsHandleCreated)BeginInvoke((Action)(()=>old.Dispose()));
        clock.Enabled=resident.Enabled;
    }
    void Send(object value){
        if(ready&&!quitting&&view.CoreWebView2!=null)view.CoreWebView2.PostWebMessageAsJson(Json.Format(value));
    }
    void Reveal(){
        if(!unlocked||!ready||quitting)return;
        Send(new{type="show",clients=Client.Inventory()});silent=false;Show();Activate();
    }
    void OnUI(Action next){if(!IsDisposed&&!quitting&&IsHandleCreated)BeginInvoke(next);}
    void SwitchSession(object sender,SessionSwitchEventArgs args){
        switch(args.Reason){
            case SessionSwitchReason.SessionLock:OnUI(()=>Block("screen",true));break;
            case SessionSwitchReason.SessionUnlock:OnUI(()=>Block("screen",false));break;
            case SessionSwitchReason.SessionLogoff:OnUI(ResetAll);break;
            case SessionSwitchReason.RemoteDisconnect:case SessionSwitchReason.ConsoleDisconnect:
                OnUI(()=>Block("connection",true));break;
            case SessionSwitchReason.RemoteConnect:case SessionSwitchReason.ConsoleConnect:
                OnUI(()=>Block("connection",false));break;
        }
    }
    void Power(object sender,PowerModeChangedEventArgs args){
        if(args.Mode==PowerModes.Suspend)OnUI(()=>Block("power",true));
        if(args.Mode==PowerModes.Resume)OnUI(()=>Block("power",false));
    }
    void Block(string reason,bool value){
        if(quitting||!resident.Block(reason,value))return;
        Hide();
        if(value){
            if(scene=="switching")resident.Pause(true);
            receipt=null;undoPair=null;notice="";
        }
        if(resident.Enabled){
            if(!value)resident.Away(signals.IsIdle());
            Cycle();
        }else ResetAll();
    }
    void StopCheck(){
        var old=probing;probing=null;old?.Cancel();resident.Invalidate();
    }
    void Clear(){
        StopCheck();
        var old=pending;pending=null;old?.Cancel();
        pair=null;observation?.Stop();observation=null;grant=null;
    }
    void ResetAll(){
        if(quitting)return;
        Clear();resident.End();receipt=null;undoPair=null;notice="";scene="choose";Hide();MenuForScene();
        Send(new{type="reset",lease=resident.Lease});
    }
    void QuitApp(){quitting=true;Close();}
    protected override void OnFormClosing(FormClosingEventArgs args){
        if(!quitting&&args.CloseReason==CloseReason.UserClosing){
            args.Cancel=true;
            if(scene=="offer")Dismiss();else if(resident.Enabled)Hide();else ResetAll();return;
        }
        quitting=true;Clear();resident.End();clock.Dispose();tray.Visible=false;tray.Dispose();
        SystemEvents.SessionSwitch-=SwitchSession;SystemEvents.PowerModeChanged-=Power;
        view.Dispose();base.OnFormClosing(args);
        try{Directory.Delete(profile,true);}catch{}
    }
    void SelectClient(string id){
        selected=id;
        try{Directory.CreateDirectory(Path.GetDirectoryName(pref));File.WriteAllText(pref,id);}catch{}
    }
    void Extras(){
        MenuForScene();
        Send(new{type="extras",lease=resident.Lease,hasFile=receipt!=null,canUndo=undoPair!=null,note=notice});
    }
    void Cycle(string message=null,bool inventory=false){
        if(!resident.Enabled||quitting)return;
        Clear();
        if(message!=null)notice=message;
        var config=resident.Rotate(selected);
        scene=resident.State;
        MenuForScene();
        Send(new{type="cycle",lease=resident.Lease,state=scene,client=selected,note=notice,hasFile=receipt!=null,canUndo=undoPair!=null,clients=inventory?Client.Inventory():null});
        if(config!=null)observation=new Activity(config,new List<Pick>(),signals,Send);
    }
    void Tick(){
        if(!resident.Enabled||!unlocked||quitting)return;
        if(undoPair!=null&&Now>=undoUntil){undoPair=null;Extras();}
        if(scene=="offer"&&grant!=null&&grant.Expired){Dismiss();return;}
        if(scene=="busy"&&Now-busySince>130){Fail("这次没有完成，请点「继续」再试。");return;}
        if(scene=="switching"||resident.Manual)return;
        if(resident.Away(signals.IsIdle())){Hide();Cycle();return;}
        if(scene=="watch"&&observation!=null){
            if(observation.Renewal){Cycle("");return;}
            if(!observation.Step(Visible,pending==null&&grant==null&&resident.Eligible(Now)&&observation.TimeForDecision)){
                if(signals.IsIdle()){resident.Away(true);Hide();Cycle();}
                else Fail("刚才没有连上，请点「继续」再试。");
            }
        }
    }
    void Fail(string message){
        if(!resident.Enabled||quitting)return;
        resident.Pause(true);Cycle(message);
        if(unlocked){silent=true;Show();}
    }
    void Pause(bool value){
        if(!resident.Enabled||!unlocked||scene=="switching"||value==resident.Manual)return;
        if(scene=="busy"||scene=="offer")Hide();
        resident.Pause(value);resident.Away(signals.IsIdle());Cycle("");
    }
    void CancelOnce(){if(scene=="busy"){Hide();Cycle("已停止这次处理。");}}
    void Dismiss(){if(scene=="offer"){Hide();Cycle("");}}
    void Undo(){
        if(!unlocked||undoPair==null)return;
        var item=undoPair;undoPair=null;
        bool ok=Now<undoUntil&&item.Restore();
        notice=ok?"已恢复窗口原位。":"窗口有变化或已过 5 分钟，保留现在的位置。";
        Extras();if(!ok)Reveal();
    }
    void FindFile(){
        if(!unlocked||receipt==null)return;
        if(!Handoff.Locate(receipt)){receipt=null;notice="上次的文件已移动或更改。";Extras();Reveal();}
        else Hide();
    }
    async void CheckClient(string id,int key,bool change,bool activate){
        if(!Visible||!Client.Ids.Contains(id)||key<=0)return;
        if(change){
            if(selected==id||(scene!="watch"&&scene!="paused"))return;
            Clear();scene="switching";MenuForScene();
        }else{
            if(scene!="choose"||selected!=id)return;
            StopCheck();
        }
        var source=new CancellationTokenSource();probing=source;
        int epoch=resident.Lease;
        try{
            string status=await Task.Run(()=>Client.Status(id,source.Token));
            if(probing!=source||!unlocked||quitting||epoch!=resident.Lease)return;
            probing=null;
            if(change&&scene=="switching"){
                if(status=="ready"){
                    SelectClient(id);resident.Away(signals.IsIdle());Cycle("",true);
                }else{
                    resident.Pause(true);Cycle("没连上新的 AI。点「继续」仍用之前的 AI。",true);
                }
            }else if(scene=="choose"&&id==selected){
                if(activate&&status=="ready")resident.Check(id,key,Now);
                Send(new{type="checked",client=id,key,status,clients=Client.Inventory()});
            }
        }catch{
            if(probing==source&&!quitting){
                if(change)Fail("没连上新的 AI。点「继续」仍用之前的 AI。");
                else Send(new{type="checked",client=id,key,status="unknown",clients=Client.Inventory()});
            }
        }finally{if(probing==source)probing=null;source.Dispose();}
    }
    async void Submit(int key,string kind,string text,Job job=null){
        var src=new CancellationTokenSource();
        pending=src;string id=selected;int lease=resident.Lease;
        var result=new Client.Result();
        Func<bool> active=()=>src==pending&&unlocked&&!quitting&&resident.Accepts(lease)&&id==selected;
        try{
            string reply=await Task.Run(()=>Client.Run(id,kind,text,src.Token,result));
            if(!active())return;
            if(signals.IsIdle()){resident.Away(true);Hide();Cycle();return;}
            if(job!=null){
                if(scene!="busy")return;
                receipt=job.Finish(reply,Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
                bool opened=false;
                if(receipt.Current()){
                    if(id=="claude")opened=await Client.ResumeClaude(result,src.Token);
                    else opened=id=="codex"?Handoff.Codex(result.SessionId):Handoff.Front(id,receipt);
                }
                if(!active())return;
                bool located=opened||Handoff.Locate(receipt);
                Hide();
                Cycle(opened?"已交给所选 AI。文件也已保存在电脑上。":located?"已保存文件，没能打开 AI，已为你定位文件。":"文件已移动或修改。");
                return;
            }
            if(scene!="watch"||observation==null||observation.Expired()||observation.paused)return;
            var data=Json.Parse(reply);
            if(data.S("decision")=="suggest"){
                bool layout=data.S("action")=="arrange";
                if(layout&&(pair==null||!pair.Ready||undoPair!=null)){
                    pair=null;Send(new{type="reply",key,lease,text="{\"decision\":\"wait\"}"});return;
                }
                if(!layout)pair=null;
                grant=new Grant(reply,key,id,new SourceFile[0],Grant.Clock,"save",pair?.Labels);
                Send(new{type="reply",key,lease,text=reply,scope=grant.PublicView()});
            }else{pair=null;Send(new{type="reply",key,lease,text=reply});}
        }catch{
            if(active())Fail(job==null?"AI 刚才没能判断。请确认已登录，再点「继续」。":"这次没能完成。请确认已登录，再点「继续」。");
        }finally{if(src==pending)pending=null;src.Dispose();}
    }
    void Receive(Map m){
        string cmd=m.S("cmd"),id=m.S("client");int key=m.I("key");
        if(cmd=="ready"&&!ready){
            ready=true;
            Send(new{type="init",selected,clients=Client.Inventory(),windowSignals=true});return;
        }
        if(!ready||quitting||!unlocked)return;
        bool valid=resident.Accepts(m.I("lease"));
        switch(cmd){
            case "loaded":if(!loaded){loaded=true;Opacity=1;Reveal();}break;
            case "size":ResizeSurface(m.I("height"));break;
            case "check":CheckClient(id,key,false,m.B("activate"));break;
            case "select":
                if(!Visible||scene!="choose"||!Client.Ids.Contains(id))return;
                Clear();if(m.B("auto"))selected=id;else SelectClient(id);break;
            case "change":if(valid)CheckClient(id,key,true,false);break;
            case "open":if(Visible&&scene=="choose"&&selected==id)Handoff.Front(id);break;
            case "example":
                if(!Visible||scene!="choose"||selected!=id||m.Count!=2)return;
                try{
                    if(id=="workbuddy"){
                        if(Client.Desktop(id)==null)throw new InvalidOperationException();
                        Clipboard.SetText(Handoff.Sample);
                    }
                    if(!Handoff.Preview(id))throw new InvalidOperationException();
                    Hide();
                }catch{Send(new{type="message",text="没能打开，请检查这个 AI 是否已安装。"});}
                break;
            case "drag":if(Visible){ReleaseCapture();SendMessage(Handle,0xA1,new IntPtr(2),IntPtr.Zero);}break;
            case "reveal":if(valid&&Visible&&scene==resident.State)FindFile();break;
            case "undo":if(valid&&Visible&&scene==resident.State)Undo();break;
            case "start":
                if(resident.Enabled)return;
                if(!Visible||scene!="choose"||!resident.Begin(m,selected,Now)){ResetAll();return;}
                SelectClient(selected);Hide();resident.Away(signals.IsIdle());Cycle("");break;
            case "beat":if(valid)observation?.Beat();break;
            case "pause":if(valid&&m.ContainsKey("paused")&&m["paused"] is bool)Pause(m.B("paused"));break;
            case "quiet":if(valid)Hide();break;
            case "end":if(valid||scene=="choose")ResetAll();break;
            case "cancel":if(valid)CancelOnce();break;
            case "dismiss":if(valid&&m.I("proposal")==grant?.Key)Dismiss();break;
            case "invalid":if(valid&&scene=="watch")Fail("AI 的回复不清楚，请点「继续」再试。");break;
            case "request":
                if(!valid||scene!="watch")return;
                var summary=Json.Parse(m.S("text"));
                if(id!=selected||pending!=null||grant!=null||key<=0||m.S("kind")!="decision"||!observation.Allow(summary,id)||!resident.Reserve(Now)){
                    Fail("刚才没有连上，请点「继续」再试。");return;
                }
                pair=undoPair==null?WindowPair.TryGet(observation.Recent,summary.Strings("foreground")):null;
                if(pair!=null)summary["pair"]=pair.Labels;
                Submit(key,"decision",Json.Format(summary));break;
            case "offer":
                if(!valid||key<=0||grant==null||key!=grant.Key||pending!=null||scene!="watch"||grant.ClientId!=selected||grant.Expired||observation.Expired()||observation.paused)return;
                observation.Stop();observation=null;scene="offer";resident.Quiet(Now);MenuForScene();silent=true;Show();break;
            case "take":
                if(!Visible||scene!="offer"||pending!=null||grant==null)return;
                var offer=grant;grant=null;Hide();busySince=Now;scene="busy";MenuForScene();
                try{
                    if(offer.Layout){
                        TakeIssue.Check(pair!=null,"changed");
                        offer.AcceptLayout(m,selected,Grant.Clock,pair.Labels);
                        TakeIssue.Check(pair.Arrange(),"changed");
                        undoPair=pair;undoUntil=Now+300;Cycle("已并排放好。5 分钟内可以恢复原位。");return;
                    }
                    var job=offer.Accept(m,selected,Grant.Clock);
                    Handoff.Front(selected);
                    Submit(key,job.Kind,job.Input,job);
                }catch{Cycle("这条建议已失效，没有继续操作。");}
                break;
        }
    }
}
}

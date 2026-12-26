using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Interop;
using System.Windows.Threading;
using Microsoft.Win32;
using Windows.Networking.Connectivity;
using static Flow.Native;

namespace Flow;

static class Native {
    [StructLayout(LayoutKind.Sequential)] internal struct Power {
        public byte AC,Flags,Level,Saver;
        public uint Life,Full;
    }
    [DllImport("kernel32")] internal static extern bool GetSystemPowerStatus(out Power p);
    [DllImport("user32")] internal static extern bool RegisterHotKey(IntPtr hwnd,int id,uint modifiers,uint key);
    [DllImport("user32")] internal static extern bool UnregisterHotKey(IntPtr hwnd,int id);
    [DllImport("user32")] internal static extern void keybd_event(byte key,byte scan,uint flags,UIntPtr info);
    [DllImport("shell32")] static extern int SHGetKnownFolderPath(ref Guid id,uint flags,IntPtr token,out IntPtr path);
    internal static string ShotDirectory(){
        Guid id=new("B7BEDE81-DF94-4682-A7D8-57A52620B86F");
        if(SHGetKnownFolderPath(ref id,0x4000,IntPtr.Zero,out var path)==0){
            try{if(Marshal.PtrToStringUni(path) is string folder)return folder;}
            finally{Marshal.FreeCoTaskMem(path);}
        }
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),"Screenshots");
    }
    internal static void Media(byte code){
        keybd_event(code,0,0,UIntPtr.Zero); keybd_event(code,0,2,UIntPtr.Zero);
    }
    internal static BitmapSource Decode(byte[] bytes,bool thumb){
        using var io=new MemoryStream(bytes,false);
        var frame=BitmapFrame.Create(io,BitmapCreateOptions.DelayCreation,BitmapCacheOption.None);
        if(frame.PixelWidth<=0||frame.PixelHeight<=0||(long)frame.PixelWidth*frame.PixelHeight>60_000_000)throw new InvalidDataException();
        io.Position=0;
        var image=new BitmapImage();image.BeginInit();
        image.CacheOption=BitmapCacheOption.OnLoad;
        image.StreamSource=io;
        if(thumb){if(frame.PixelWidth>=frame.PixelHeight)image.DecodePixelWidth=300;else image.DecodePixelHeight=200;}
        image.EndInit();image.Freeze();return image;
    }
    internal static (string name,int bars) Link(){
        try{
            var p=NetworkInformation.GetInternetConnectionProfile();
            if(p==null)return ("离线",0);
            if(!p.IsWlanConnectionProfile)return (p.IsWwanConnectionProfile?"移动网络":"其他网络",0);
            var cost=p.GetConnectionCost().NetworkCostType;
            return (cost is NetworkCostType.Fixed or NetworkCostType.Variable?"计费 Wi-Fi":"Wi-Fi",Math.Clamp((int)(p.GetSignalBars()??0),0,4));
        }catch{return ("状态未知",0);}
    }
}
sealed class Mark:FrameworkElement {
    public Power Battery;
    public string Route="状态未知";
    public int Bars;
    protected override void OnRender(DrawingContext g){
        Brush dim=Island.B("#515157"),white=Brushes.White;
        var tint=Battery.Saver==1?Island.B("#FFD866"):(Battery.Flags!=255 && (Battery.Flags&8)!=0)?Island.B("#7DE8B7"):Battery.Level<=20?Island.B("#FF786E"):white;
        void Arc(double cy,double radius,double a,double b,double thick,Brush brush){
            Point P(double angle)=>new(22+radius*Math.Cos(angle*Math.PI/180),cy+radius*Math.Sin(angle*Math.PI/180));
            var s=new StreamGeometry();
            using(var c=s.Open()){
                c.BeginFigure(P(a),false,false);
                c.ArcTo(P(b),new Size(radius,radius),0,b-a>180,SweepDirection.Clockwise,true,false);
            }
            var pen=new Pen(brush,thick){StartLineCap=PenLineCap.Round,EndLineCap=PenLineCap.Round};
            g.DrawGeometry(null,pen,s);
        }
        Arc(20.5,12.5,-187,7,2.3,dim);
        if(Battery.Level<=100)Arc(20.5,12.5,-187,-187+194*Math.Max(1,(int)Battery.Level)/100.0,2.3,tint);
        if(Route=="计费 Wi-Fi"){
            var p=new Pen(white,1.55);
            g.DrawRoundedRectangle(null,p,new Rect(14.5,13.5,9,6),3,3);
            g.DrawRoundedRectangle(null,p,new Rect(20.5,13.5,9,6),3,3);
        } else if(Route=="其他网络"){
            g.DrawRoundedRectangle(null,new Pen(white,1.5),new Rect(16,12,12,8),1,1);
            g.DrawLine(new Pen(white,1.6),new Point(19,22),new Point(25,22));
        }else{
            var c=Route=="Wi-Fi"?white:dim;
            Arc(20.5,8.6,-132,-48,1.7,c);Arc(20.5,5.2,-130,-50,1.7,c);
            g.DrawEllipse(c,null,new Point(22,19),1.35,1.35);
            if(Route=="离线")g.DrawLine(new Pen(white,1.5),new Point(16,11),new Point(28,22));
        }
        for(int i=0;i<4;i++)g.DrawEllipse(i<Bars?white:dim,null,new Point(15.25+4.5*i,24.5),1.35,1.35);
    }
}

sealed class Island:Window {
    readonly Canvas host=new(), body=new(){Width=404,Height=254}, rest=new(), orb=new();
    readonly Border skin=new(){Background=Brushes.Black,ClipToBounds=true};
    readonly RectangleGeometry clip=new();
    readonly Mark mark=new(){Width=44,Height=34};
    readonly Shelf store=new();
    readonly Countdown timer=new();
    readonly DispatcherTimer pulse=new(){Interval=TimeSpan.FromSeconds(1)};
    readonly Stopwatch clock=new();
    readonly MediaPlayer player=new();
    readonly string folder;
    readonly bool testing;
    static readonly Brush mint=B("#A1F2D8"),quiet=B("#C2C5CC"),plate=B("#1EFFFFFF");
    readonly string prefs=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"FlowIsland");
    string[] apps=[];
    readonly string[] titles=["常用","暂存","专注","音乐","剪贴","电量"];
    readonly string[] icons=["\uECA5","\uE8B7","\uE916","\uE8D6","\uE8C8","\uE945"];
    readonly TextBlock mini=Text("",12,Brushes.White,true);
    TextBlock? countdown;
    readonly TextBlock banner=Text("",12,mint,true);
    readonly HashSet<string> seenShots=new(StringComparer.OrdinalIgnoreCase);
    readonly Dictionary<string,BitmapSource> thumbs=new();
    readonly Dictionary<string,ImageSource> appIcons=new();
    DateTime since=DateTime.UtcNow;
    string audio="",notice="";
    long toastEnds;
    int tab,sub=-1,shotsOffset,textOffset,fileOffset,tick;
    double progress,source,target,duration;
    bool opened,working,animation,pinned,images=true,collect=true,loading,choosing,playing,registered,dragging;
    IntPtr handle;
    static readonly Brush Full=new LinearGradientBrush(Color.FromArgb(252,9,10,14),Color.FromArgb(242,45,47,54),90);
    static readonly Brush Lens=new LinearGradientBrush(new GradientStopCollection{
        new(Colors.Black,0),new(Color.FromRgb(18,17,25),.50),new(Color.FromRgb(115,108,115),.61),
        new(Color.FromArgb(210,56,53,61),.7),new(Color.FromArgb(218,183,168,153),1)},90);
    public static SolidColorBrush B(string hex){var b=new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));b.Freeze();return b;}
    static TextBlock Text(string s,double size,Brush ink,bool bold=false)=>new(){
        Text=s,FontSize=size,Foreground=ink,FontWeight=bold?FontWeights.SemiBold:FontWeights.Normal,
        VerticalAlignment=VerticalAlignment.Center,HorizontalAlignment=HorizontalAlignment.Center,
        TextTrimming=TextTrimming.CharacterEllipsis,MaxWidth=368,IsHitTestVisible=false};
    static void Put(Canvas c,FrameworkElement v,double x,double y,double w,double h){
        v.Width=w;v.Height=h;Canvas.SetLeft(v,x);Canvas.SetTop(v,y);c.Children.Add(v);
    }
    static void SystemIcon(TextBlock t){t.FontFamily=new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");}
    void Label(string text,double x,double y,double w,double h,double size=13,bool bold=false,Brush? ink=null){
        var t=Text(text,size,ink??Brushes.White,bold);t.MaxWidth=w;
        Put(body,new Grid{Children={t}},x,y,w,h);
    }
    Border Action(string name,double x,double y,double width,double height,Action go,bool highlight=false,string icon="",bool bare=false){
        var normal=highlight?mint:bare?Brushes.Transparent:plate;
        var text=Text(icon.Length>0?icon:name,icon.Length>0?16:13,highlight?Brushes.Black:Brushes.White,true);
        text.MaxWidth=width-8;
        if(icon.Length>0)SystemIcon(text);
        var b=new Border{CornerRadius=new CornerRadius(height/2),Background=normal,Cursor=Cursors.Hand,Child=text,ToolTip=name};
        System.Windows.Automation.AutomationProperties.SetName(b,name);
        b.MouseEnter+=(_,_)=>b.Background=highlight?Brushes.White:B("#32FFFFFF");
        b.MouseLeave+=(_,_)=>b.Background=normal;
        b.MouseLeftButtonUp+=(_,e)=>{e.Handled=true;if(!dragging)go();};
        Put(body,b,x,y,width,height);return b;
    }
    void ToolIcon(string name,string glyph,double x,double y,Action run,bool chosen=false){
        var b=Action(name,x,y,36,36,run,false,glyph,!chosen);
        if(chosen)b.BorderBrush=B("#3AFFFFFF");
    }
    void Notice(string message){
        notice=message;toastEnds=Environment.TickCount64+1800;
        banner.Text=message;banner.Visibility=Visibility.Visible;
    }
    void Launch(string path){
        try{Process.Start(new ProcessStartInfo(path){UseShellExecute=true});if(!pinned)Toggle(false);}
        catch {Notice("无法打开此项目");}
    }
    void SaveApps(){
        if(testing)return;
        try{Directory.CreateDirectory(prefs);File.WriteAllLines(Path.Combine(prefs,"apps.txt"),apps);}
        catch{Notice("未能保存常用应用");}
    }
    void Dialog(Action run){choosing=true;try{run();}finally{choosing=false;}}
    void Pick(int kind){
        Dialog(()=>{
            var dialog=new OpenFileDialog{Multiselect=kind==1,Filter=kind==0?"应用程序|*.exe;*.lnk":kind==1?"所有文件|*.*":"本地音乐|*.mp3;*.wav;*.m4a;*.wma"};
            if(dialog.ShowDialog(this)!=true)return;
            if(kind==0){apps=apps.Prepend(dialog.FileName).Distinct(StringComparer.OrdinalIgnoreCase).Take(6).ToArray();SaveApps();}
            if(kind==1){foreach(var file in dialog.FileNames)store.AddFile(file);fileOffset=0;}
            if(kind==2){audio=dialog.FileName;player.Open(new Uri(audio));player.Play();playing=true;}
            Draw();
        });
    }
    public Island(bool verify=false,string? testDir=null){
        testing=verify;folder=testDir??ShotDirectory();
        Title="Flow Island";FontFamily=new FontFamily("Segoe UI, Microsoft YaHei UI");
        AllowsTransparency=true;WindowStyle=WindowStyle.None;ResizeMode=ResizeMode.NoResize;
        Background=Brushes.Transparent;Topmost=true;ShowActivated=false;ShowInTaskbar=false;
        Width=404;Height=254;UseLayoutRounding=true;Content=host;AllowDrop=true;
        Put(host,skin,0,0,404,254);host.Clip=clip;
        Put(host,body,0,0,404,254);Put(host,orb,172,0,60,56);
        Put(host,rest,142,0,120,34);Put(rest,mark,0,0,44,34);
        var shine=new Border{Background=new LinearGradientBrush(new GradientStopCollection{
            new(Colors.Transparent,0),new(Colors.Aqua,.25),new(Colors.White,.5),new(Colors.Plum,.75),new(Colors.Transparent,1)},0),CornerRadius=new CornerRadius(2)};
        Put(orb,shine,2,32,56,2);Put(orb,new Grid{Children={mini}},3,4,54,24);
        string sys=Environment.SystemDirectory;
        apps=["explorer.exe",Path.Combine(sys,"notepad.exe"),"calc.exe","mspaint.exe","control.exe","taskmgr.exe"];
        if(!testing){
            try{
                var file=Path.Combine(prefs,"apps.txt");
                if(File.Exists(file))apps=File.ReadAllLines(file).Where(x=>File.Exists(x) && Path.GetExtension(x).ToLowerInvariant() is ".exe" or ".lnk").Take(6).ToArray();
                collect=!File.Exists(Path.Combine(prefs,"paused"));
            }catch{}
        }
        if(!testing){
            var watcher=new DispatcherTimer { Interval=TimeSpan.FromSeconds(1.25) };
            watcher.Tick+=(_,_)=>{if(collect)_=Scan();};
            watcher.Start();Closed+=(_,_)=>watcher.Stop();
        }
        SourceInitialized+=(_,_)=>{
            handle=new WindowInteropHelper(this).Handle;
            registered=RegisterHotKey(handle,711,0x4003,0x20);
            HwndSource.FromHwnd(handle)?.AddHook(Hook);Position();
        };
        SystemParameters.StaticPropertyChanged+=OnScreen;
        Closed+=(_,_)=>{SystemParameters.StaticPropertyChanged-=OnScreen;CompositionTarget.Rendering-=Render;
            if(registered)UnregisterHotKey(handle,711);pulse.Stop();player.Close();};
        Deactivated+=(_,_)=>{if(!pinned&&!choosing&&!dragging&&opened)Toggle(false);};
        PreviewMouseLeftButtonDown+=(_,e)=>{if(!opened){e.Handled=true;Toggle(true);}};
        PreviewMouseRightButtonDown+=(_,e)=>{if(!opened){e.Handled=true;Menu();}};
        PreviewKeyDown+=(_,e)=>{if(e.Key==Key.Escape){if(sub>=0){sub=-1;Draw();}else Toggle(false);e.Handled=true;}};
        DragEnter+=(_,e)=>{if(e.Data.GetDataPresent(DataFormats.FileDrop)&&!dragging){tab=1;Toggle(true);}};
        Drop+=(_,e)=>{if(e.Data.GetData(DataFormats.FileDrop) is string[] files &&!dragging){
            foreach(var p in files)store.AddFile(p);tab=1;fileOffset=0;Draw();}};
        player.MediaEnded+=(_,_)=>{playing=false;player.Position=TimeSpan.Zero;Update();};
        player.MediaFailed+=(_,_)=>{playing=false;audio="";Notice("音频格式不可用");Update();};
        pulse.Tick+=(_,_)=>Update();
        if(!testing){Update();pulse.Start();}
        Draw();Apply(0);
    }
    void Position(){Left=Math.Round((SystemParameters.PrimaryScreenWidth-Width)/2);Top=Math.Max(5,SystemParameters.WorkArea.Top+5);}
    void OnScreen(object? sender,System.ComponentModel.PropertyChangedEventArgs args){Dispatcher.BeginInvoke(new Action(Position));}
    IntPtr Hook(IntPtr hwnd,int msg,IntPtr w,IntPtr l,ref bool handled){
        if(msg==0x0312&&w.ToInt32()==711){Toggle(!opened);handled=true;}
        return IntPtr.Zero;
    }
    void Menu(){
        var menu=new ContextMenu();
        void Add(string title,Action action){var item=new MenuItem{Header=title};item.Click+=(_,_)=>action();menu.Items.Add(item);}
        Add(registered?"展开   Ctrl + Alt + 空格":"展开 · 快捷键被占用",()=>Toggle(true));
        Add(collect?"暂停截图暂存":"开启截图暂存",ToggleCollect);
        Add("退出 Flow Island",Close);
        menu.PlacementTarget=this;menu.IsOpen=true;
    }
    void Toggle(bool show){
        if(show==opened && !animation)return;
        opened=show;sub=-1;
        if(show){
            if(!testing)Activate();
            tab=timer.Running?2:playing?3:tab;
            Draw();
        }else pinned=false;
        source=progress;target=show?1:0;duration=(show?400:340)*Math.Abs(target-source);
        CompositionTarget.Rendering-=Render;
        if(duration<16||!SystemParameters.ClientAreaAnimation||testing){animation=false;Apply(target);return;}
        clock.Restart();animation=true;CompositionTarget.Rendering+=Render;
    }
    void Render(object? sender,EventArgs args){
        double f=Math.Min(1,clock.Elapsed.TotalMilliseconds/duration);
        Apply(source+(target-source)*f);
        if(f>=1){animation=false;CompositionTarget.Rendering-=Render;clock.Stop();}
    }
    void Apply(double value){
        progress=value;
        var (w,h)=Motion.Shape(value,working);double r=Math.Min(34,h/2);
        clip.Rect=new Rect((404-w)/2,0,w,h);clip.RadiusX=clip.RadiusY=r;
        body.Opacity=Math.Clamp((value-(working?0:.23))/.36,0,1);
        body.IsHitTestVisible=opened&&value>.86;
        rest.Opacity=working?0:Math.Clamp(1-value*8,0,1);
        orb.Opacity=working?1-body.Opacity:Math.Clamp(Math.Min(value/.18,(.43-value)/.17),0,1);
        skin.Background=value>.36?Full:working||value>.08?Lens:Brushes.Black;
        skin.Width=w;skin.Height=h;skin.CornerRadius=new CornerRadius(r);Canvas.SetLeft(skin,(404-w)/2);
    }
    string TimeText(){int s=timer.Left(DateTimeOffset.UtcNow);return $"{s/60:00}:{s%60:00}";}
    void Update(){
        if(timer.Finish(DateTimeOffset.UtcNow)){Notice("专注完成");if(opened)Draw();}
        bool active=timer.Running||playing;
        mini.Text=timer.Running?TimeText():playing?"♫":"";
        if(countdown!=null)countdown.Text=TimeText();
        if(active!=working){working=active;if(!animation)Apply(opened?1:0);}
        if(Environment.TickCount64>=toastEnds)banner.Visibility=Visibility.Hidden;
        if(tick++%5==0){
            if(GetSystemPowerStatus(out var power))mark.Battery=power;
            _=Task.Run(Link).ContinueWith(t=>Dispatcher.BeginInvoke(new Action(()=>{
                if(t.IsCompletedSuccessfully){(mark.Route,mark.Bars)=t.Result;mark.InvalidateVisual();}
            })));
            if(opened && tab==0 && sub<0 && DateTime.Now.Second<5 && !choosing && !dragging)Draw();
        }
    }
    void ToggleCollect(){
        collect=!collect;since=DateTime.UtcNow;seenShots.Clear();
        if(!testing){
            try{
                Directory.CreateDirectory(prefs);
                var pref=Path.Combine(prefs,"paused");
                if(collect)File.Delete(pref);else File.WriteAllText(pref,"1");
            }catch{Notice("设置仅在本次运行有效");}
        }
        Draw();
    }
    async Task Scan(){
        if(loading||!collect)return;
        loading=true;
        var start=since;
        var seen=new HashSet<string>(seenShots,StringComparer.OrdinalIgnoreCase);
        try{
            var incoming=await Task.Run(()=>{
                var found=new List<(Shot image,string stamp,BitmapSource thumb)>();
                if(!Directory.Exists(folder))return found;
                var paths=Directory.EnumerateFiles(folder).Where(x=>Shelf.Eligible(x,start)).OrderByDescending(File.GetCreationTimeUtc).Take(12).Reverse().ToArray();
                int sum=0;
                foreach(var path in paths.Reverse()){
                    try{
                        string key=path+File.GetCreationTimeUtc(path).Ticks;
                        if(seen.Contains(key))continue;
                        if(sum+new FileInfo(path).Length>Shelf.MaxTotal)break;
                        var bytes=File.ReadAllBytes(path);
                        var bmp=Decode(bytes,true);sum+=bytes.Length;
                        found.Add((new Shot(path,bytes),key,bmp));
                    }catch{}
                }
                found.Reverse();return found;
            });
            if(!collect||since!=start)return;
            foreach(var item in incoming){store.Add(item.image);seenShots.Add(item.stamp);thumbs[item.image.File]=item.thumb;}
            if(incoming.Count>0){
                foreach(string name in thumbs.Keys.Where(k=>!store.Shots.Any(s=>s.File==k)).ToArray())thumbs.Remove(name);
                images=true;shotsOffset=0;
                if(opened)Draw();
            }
        }catch(IOException){}catch(UnauthorizedAccessException){Notice("截图目录无法访问");}
        finally{loading=false;}
    }
    void Draw(){
        body.Children.Clear();countdown=null;
        for(int j=0;j<6;j++){int i=j;
            ToolIcon(titles[i],icons[i],16+48*i,16,()=>{tab=i;sub=-1;Draw();},i==tab);}
        ToolIcon("固定","\uE718",304,16,()=>{pinned=!pinned;Draw();},pinned);
        ToolIcon("收起","\uE70E",352,16,()=>Toggle(false));
        if(store.Shots.Count>0 && tab!=4)Put(body,new Border{Background=mint,CornerRadius=new CornerRadius(3)},237,20,5,5);
        switch(tab){case 0:Home();break;case 1:Files();break;case 2:FocusView();break;case 3:Music();break;case 4:Notes();break;case 5:Energy();break;}
        banner.MaxWidth=350;Put(body,banner,22,225,360,20);
        banner.Text=notice;banner.TextAlignment=TextAlignment.Center;
        banner.Visibility=Environment.TickCount64<toastEnds?Visibility.Visible:Visibility.Hidden;
    }
    void Home(){
        string[] options=["网络","蓝牙","声音","键盘","显示","节电模式"];
        string[] uris=["network-wifi","bluetooth","sound","typing","display","powersleep"];
        string[] symbols=["\uE701","\uE702","\uE767","\uE765","\uE7F4","\uEBA9"];
        if(sub>=0){
            int selection=sub;
            ToolIcon("返回","\uE72B",16,65,()=>{sub=-1;Draw();});
            Label(options[selection],58,65,288,36,16,true);
            Label(selection switch{0=>mark.Route+(mark.Bars>0?$"   ·   {mark.Bars}/4":""),1=>"管理已配对设备",2=>"系统输出音量",3=>"输入与键盘偏好",4=>"亮度、缩放与分辨率",_=>mark.Battery.Saver==1?"节电模式已开启":"电源与电池"},24,107,356,32,18,true);
            if(selection==2){ToolIcon("减小音量","\uE738",132,142,()=>Media(174));ToolIcon("静音","\uE74F",184,142,()=>Media(173));ToolIcon("增大音量","\uE710",236,142,()=>Media(175));}
            Action("打开系统设置",88,186,228,34,()=>Launch("ms-settings:"+uris[selection]),true);return;
        }
        for(int j=0;j<apps.Length;j++){
            int idx=j;string app=apps[idx];
            string path=Path.IsPathRooted(app)?app:app=="explorer.exe"?Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),app):Path.Combine(Environment.SystemDirectory,app);
            var b=Action(Path.GetFileNameWithoutExtension(app),22+j*61,67,54,54,()=>Launch(path),false,"\uE8A9",true);
            try{
                if(!appIcons.TryGetValue(path,out var src)){
                    var info=new SHFILEINFO();
                    if(SHGetFileInfo(path,0,ref info,(uint)Marshal.SizeOf<SHFILEINFO>(),0x100)!=IntPtr.Zero && info.icon!=IntPtr.Zero){
                        try{src=Imaging.CreateBitmapSourceFromHIcon(info.icon,Int32Rect.Empty,BitmapSizeOptions.FromEmptyOptions());src.Freeze();appIcons[path]=src;}
                        finally{DestroyIcon(info.icon);}
                    }
                }
                if(src!=null)b.Child=new Image{Width=34,Height=34,Source=src,Stretch=Stretch.Uniform};
            }catch{}
            b.MouseRightButtonUp+=(_,e)=>{e.Handled=true;apps=apps.Where((_,k)=>k!=idx).ToArray();SaveApps();Draw();};
        }
        Put(body,new Border{Background=B("#36FFFFFF")},24,132,356,1);
        for(int j=0;j<6;j++){int i=j;ToolIcon(options[i],symbols[i],16+i*48,142,()=>{sub=i;Draw();},i==5&&mark.Battery.Saver==1);}
        ToolIcon("添加常用应用","\uE710",304,142,()=>Pick(0));
        ToolIcon("偏好与退出","\uE712",352,142,Menu);
        Label(DateTime.Now.ToString("M 月 d 日"),14,184,112,36,14,true);
        Label(DateTime.Now.ToString("HH:mm"),150,184,104,36,16,true);
        Label(mark.Battery.Level<=100?mark.Battery.Level+"%":"交流电源",287,184,100,36,14,true,mint);
    }
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
    struct SHFILEINFO {public IntPtr icon;public int index;public uint attr;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=260)]public string display;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=80)]public string type;}
    [DllImport("shell32",CharSet=CharSet.Unicode)]static extern IntPtr SHGetFileInfo(string path,uint attributes,ref SHFILEINFO info,uint size,uint flags);
    [DllImport("user32")]static extern bool DestroyIcon(IntPtr icon);
    void AttachDrag(Border card,string path){
        Point start=new();bool armed=false;
        card.PreviewMouseLeftButtonDown+=(_,e)=>{armed=true;start=e.GetPosition(this);};
        card.MouseMove+=(_,e)=>{
            if(!armed||e.LeftButton!=MouseButtonState.Pressed||dragging||(e.GetPosition(this)-start).Length<6)return;
            armed=false;
            if(!File.Exists(path)&&!Directory.Exists(path)){Notice("文件已移动");return;}
            dragging=true;
            try{DragDrop.DoDragDrop(card,new DataObject(DataFormats.FileDrop,new[]{path}),DragDropEffects.Copy);}
            finally{dragging=false;}
        };
    }
    void Files(){
        if(store.Files.Count==0){
            Label("把文件拖到这里",20,76,364,48,22,true);
            Label("拖出以复制，清空只移除引用",20,124,364,24,13,false,quiet);
        }
        if(fileOffset>=store.Files.Count)fileOffset=0;
        for(int j=0;j<3&&j+fileOffset<store.Files.Count;j++){
            string path=store.Files[j+fileOffset];
            var b=Action(Path.GetFileName(path),18,65+j*37,322,33,()=>{
                try{Clipboard.SetFileDropList(new System.Collections.Specialized.StringCollection{path});Notice("已复制文件");}
                catch{Notice("未能复制");}
            });
            AttachDrag(b,path);ToolIcon("移除","\uE711",352,63+j*37,()=>{store.Files.Remove(path);Draw();});
        }
        if(store.Files.Count>3)Action("下一页",16,182,78,36,()=>{fileOffset=(fileOffset+3>=store.Files.Count)?0:fileOffset+3;Draw();});
        Action("清空",100,182,75,36,()=>{store.Files.Clear();Draw();});
        Action("选择文件",184,182,204,36,()=>Pick(1),true);
    }
    void FocusView(){
        countdown=Text(TimeText(),35,Brushes.White,true);
        Put(body,new Grid{Children={countdown}},16,58,372,58);
        int[] lengths=[5,15,25,45];
        for(int j=0;j<4;j++){int n=lengths[j];
            if(!timer.Running)Action(n+" 分钟",18+93*j,121,87,31,()=>{timer.Reset(n);Draw();},timer.Duration==n*60);}
        if(timer.Running)Label("计时中",20,121,364,31,13,false,mint);
        Action(timer.Running?"暂停":timer.Duration==timer.Paused?"开始专注":"继续",32,173,247,40,()=>{timer.Toggle(DateTimeOffset.UtcNow);Update();Draw();},true);
        Action("重置",289,173,83,40,()=>{timer.Reset(timer.Duration/60);Update();Draw();});
    }
    void Music(){
        Label(audio.Length==0?"系统播放":Path.GetFileNameWithoutExtension(audio),26,62,352,46,19,true);
        ToolIcon("上一首","\uE892",117,114,()=>{if(audio=="")Media(177);else player.Position=TimeSpan.Zero;});
        ToolIcon("播放或暂停",playing?"\uE769":"\uE768",184,114,()=>{
            if(audio==""){Media(179);return;}
            if(playing)player.Pause();else player.Play();playing=!playing;Update();Draw();},true);
        ToolIcon(audio==""?"下一首":"停止",audio==""?"\uE893":"\uE71A",251,114,()=>{if(audio=="")Media(176);else StopMusic();});
        Action("打开本地音乐",30,176,205,37,()=>Pick(2),true);
        Action("系统控制",244,176,130,37,StopMusic);
    }
    void StopMusic(){player.Close();audio="";playing=false;Update();Draw();}
    void Notes(){
        Action($"截图  {store.Shots.Count}",16,61,182,30,()=>{images=true;Draw();},images);
        Action($"文字  {store.Texts.Count}",206,61,182,30,()=>{images=false;Draw();},!images);
        if(images){
            if(store.Shots.Count==0)Label(collect?"等待新截图保存到系统截图目录":"已暂停截图暂存",22,111,360,34,14,false,quiet);
            for(int j=0;j<3 && shotsOffset+j<store.Shots.Count;j++){
                var item=store.Shots[shotsOffset+j];
                var b=Action("复制截图",16+126*j,100,120,68,()=>{
                    try{Clipboard.SetImage(Decode(item.Bytes,false));Notice("已复制截图");}catch{Notice("未能复制图片");}});
                b.CornerRadius=new CornerRadius(12);
                b.Child=new Image{Source=thumbs[item.File],Margin=new Thickness(4),Stretch=Stretch.Uniform};
                AttachDrag(b,item.File);
            }
            if(store.Shots.Count>3)Action("下一组",16,181,75,36,()=>{shotsOffset=shotsOffset+3>=store.Shots.Count?0:shotsOffset+3;Draw();});
            Action(collect?"暂停截图暂存":"开启截图暂存",182,181,206,36,ToggleCollect);
        }else{
            if(store.Texts.Count==0)Label("只在你点击时读取剪贴板文字",20,111,364,34,14,false,quiet);
            for(int j=0;j<2 && textOffset+j<store.Texts.Count;j++){
                string val=store.Texts[textOffset+j];
                Action(val.ReplaceLineEndings(" "),16,98+j*36,372,32,()=>{
                    try{Clipboard.SetText(val);Notice("已复制文字");}catch{Notice("剪贴板忙碌");}});
            }
            if(store.Texts.Count>2)Action("下一页",16,181,75,36,()=>{textOffset=textOffset+2>=store.Texts.Count?0:textOffset+2;Draw();});
            Action("暂存剪贴板文字",182,181,206,36,()=>{
                try{
                    if(Clipboard.ContainsData("ExcludeClipboardContentFromMonitorProcessing")||Clipboard.ContainsData("Clipboard Viewer Ignore")){Notice("已跳过受保护内容");return;}
                    string text=Clipboard.GetText();
                    if(string.IsNullOrWhiteSpace(text)||text.Length>131072){Notice("没有可暂存的短文本");return;}
                    store.AddText(text);textOffset=0;Draw();
                }catch{Notice("剪贴板忙碌");}
            },true);
        }
        Action("清空",98,181,76,36,()=>{if(images){store.Shots.Clear();thumbs.Clear();shotsOffset=0;}else{store.Texts.Clear();textOffset=0;}Draw();});
    }
    void Energy(){
        var p=mark.Battery;
        Label(p.Level<=100?p.Level+"%":"交流电源",22,66,360,55,33,true,mint);
        Label((p.AC==1?"已接入电源":"电池供电")+(p.Saver==1?"   ·   节电模式":"   ·   标准模式"),20,123,364,27,14);
        Action("打开电源与电池设置",59,174,286,41,()=>Launch("ms-settings:powersleep"),true);
    }
    async Task Verify(string output){
        CoreChecks.Run();
        if(!registered||handle==IntPtr.Zero)throw new Exception("hotkey/handle");
        Directory.CreateDirectory(output);
        void Capture(string name){
            host.UpdateLayout();
            var bitmap=new RenderTargetBitmap(808,508,192,192,PixelFormats.Pbgra32);
            bitmap.Render(host);
            var pixels=new byte[808*508*4];bitmap.CopyPixels(pixels,808*4,0);
            if(pixels[3]!=0||pixels[(20*808+404)*4+3]<100)throw new Exception("Silhouette "+name);
            var enc=new PngBitmapEncoder();enc.Frames.Add(BitmapFrame.Create(bitmap));
            using var stream=File.Create(Path.Combine(output,name+".png"));enc.Save(stream);
        }
        mark.Battery=new Power{Level=74};mark.Route="Wi-Fi";mark.Bars=3;
        Capture("idle");
        Apply(.22);Capture("orb");Apply(0);Toggle(true);
        for(int i=0;i<6;i++){tab=i;Draw();Capture("page"+i);}
        tab=0;
        for(int i=0;i<6;i++){sub=i;Draw();Capture("detail"+i);}
        sub=-1;tab=4;
        Directory.CreateDirectory(folder);
        string path=Path.Combine(folder,"Test.png");File.Copy(Path.Combine(output,"page2.png"),path);
        await Scan();
        if(store.Shots.Count!=1||thumbs.Count!=1)throw new Exception("screenshot");
        Draw();Capture("shelf");
        ToggleCollect();store.Shots.Clear();
        await Scan();if(store.Shots.Count!=0||!File.Exists(path))throw new Exception("pause");
        Toggle(false);if(progress!=0||opened)throw new Exception("close");
        File.WriteAllText(Path.Combine(output,"passed.txt"),"PASS packaged Windows UI, hotkey, 6 pages, 6 submenus, screenshot capture, pause, close, timer and core checks");
    }
    [STAThread] public static int Main(string[] args){
        bool test=args.Length==2&&args[0]=="--verify";
        using var instance=new Mutex(true,test?"FlowIslandTest."+Guid.NewGuid():"Local\\QW.FlowIsland",out bool first);
        if(!first)return 0;
        var app=new Application{ShutdownMode=ShutdownMode.OnMainWindowClose};
        string temp=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());
        try{
            var w=new Island(test,test?temp:null);
            if(test)w.Loaded+=async(_,_)=>{
                try{await w.Verify(Path.GetFullPath(args[1]));app.Shutdown(0);}
                catch(Exception ex){File.WriteAllText(Path.GetFullPath(args[1])+".error",ex.ToString());app.Shutdown(1);}
            };
            return app.Run(w);
        } catch(Exception ex){
            if(test)File.WriteAllText(Path.GetFullPath(args[1])+".error",ex.ToString());
            else MessageBox.Show(ex.Message,"Flow Island");
            return 1;
        }finally{if(test&&Directory.Exists(temp))Directory.Delete(temp,true);}
    }
}

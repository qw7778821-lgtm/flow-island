using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace Flow;
public sealed class Countdown {
    public int Duration {get; private set;}=1500;
    public int Paused {get; private set;}=1500;
    public DateTimeOffset? End {get;private set;}
    public bool Running => End.HasValue;
    public int Left(DateTimeOffset now)=>End.HasValue ? Math.Clamp((int)Math.Ceiling((End.Value-now).TotalSeconds),0,Duration):Paused;
    public void Reset(int minutes=25){
        if(minutes<1 || minutes>180)throw new ArgumentOutOfRangeException(nameof(minutes));
        Duration=Paused=minutes*60;End=null;
    }
    public void Toggle(DateTimeOffset now){
        if(Running){Paused=Left(now);End=null;}
        else{if(Paused==0)Paused=Duration;End=now.AddSeconds(Paused);}
    }
    public bool Finish(DateTimeOffset now){
        if(!Running || Left(now)>0)return false;
        Reset(Duration/60);return true;
    }
}
public record Shot(string File,byte[] Bytes);
public sealed class Shelf {
    public readonly List<Shot> Shots=new();
    public readonly List<string> Texts=new();
    public readonly List<string> Files=new();
    public const int MaxFile=32*1024*1024;
    public const int MaxTotal=80*1024*1024;
    public void Add(Shot shot){
        if(shot.Bytes.Length==0 || shot.Bytes.Length>MaxFile)return;
        Shots.RemoveAll(s=>s.File.Equals(shot.File,StringComparison.OrdinalIgnoreCase));
        Shots.Insert(0,shot);
        while(Shots.Count>12 || Shots.Sum(s=>s.Bytes.Length)>MaxTotal) Shots.RemoveAt(Shots.Count-1);
    }
    public void AddText(string text){
        if(string.IsNullOrWhiteSpace(text)||text.Length>131072)return;
        Texts.Remove(text);Texts.Insert(0,text);
        if(Texts.Count>12)Texts.RemoveAt(12);
    }
    public void AddFile(string path){
        if(!File.Exists(path) && !Directory.Exists(path))return;
        Files.RemoveAll(s=>s.Equals(path,StringComparison.OrdinalIgnoreCase));Files.Insert(0,path);
        if(Files.Count>40)Files.RemoveAt(40);
    }
    public static bool Eligible(string path,DateTime since){
        try{
            var file=new FileInfo(path);
            return file.Exists && file.CreationTimeUtc>=since && file.Length>0 && file.Length<=MaxFile
                && (file.Attributes & (FileAttributes.Directory|FileAttributes.Hidden|FileAttributes.ReparsePoint))==0
                && file.Extension.ToLowerInvariant() is ".png" or ".jpg" or ".jpeg" or ".bmp";
        }catch(Exception){return false;}
    }
}
public static class Motion {
    public const double W=404,H=254;
    public static (double w,double h) Shape(double phase,bool working=false) {
        double t=Math.Clamp(phase,0,1),pivot=working?0:0.22;
        if(t<pivot){
            double v=t/pivot;
            return (120-60*v*v*(3-2*v),34+22*v*v*(3-2*v)+30*v*v*(v-1));
        }
        double u=(t-pivot)/(1-pivot);
        double Ease(double n)=>1-Math.Pow(1-u,n)*(1+n*u);
        double flex=Math.Pow(Math.Sin(Math.PI*u),2)*Math.Exp(-Math.Pow((u-0.72)/0.13,2));
        return (60+(W-60)*(Ease(5.6)-0.018*flex),56+(H-56)*(Ease(4.9)-0.012*flex)+(working?0:106)*u*Math.Pow(1-u,6));
    }
}
public static class CoreChecks {
    public static void Run(){
        static void Check(bool ok,string what){if(!ok)throw new Exception(what);}
        var t=new Countdown();var now=DateTimeOffset.UtcNow;
        t.Reset(5);t.Toggle(now);Check(t.Left(now.AddSeconds(93))==207,"time");
        t.Toggle(now.AddSeconds(93));Check(t.Left(now.AddDays(1))==207,"pause");
        t.Toggle(now.AddDays(1));Check(t.Finish(now.AddDays(2))&&!t.Finish(now.AddDays(2)),"one completion");
        var shelf=new Shelf();for(int i=0;i<15;i++){shelf.Add(new Shot(i+".png",[1,2,3]));shelf.AddText(i.ToString());}
        shelf.Add(new Shot("14.PNG",[4,5]));shelf.AddText("14");
        Check(shelf.Shots.Count==12 && shelf.Texts.Count==12 && shelf.Shots[0].Bytes.Length==2,"history");
        var chunk=new byte[28*1024*1024];for(int i=0;i<3;i++)shelf.Add(new Shot("large"+i,chunk));
        Check(shelf.Shots.Count==2,"memory");
        var file=Path.Combine(Path.GetTempPath(),Guid.NewGuid()+".png");
        try{File.WriteAllBytes(file,[1,2,3]);Check(Shelf.Eligible(file,DateTime.UtcNow.AddHours(-1))&&!Shelf.Eligible(file,DateTime.UtcNow.AddHours(1)),"new images");
            shelf.AddFile(file);shelf.AddFile(file);shelf.Files.Clear();Check(File.Exists(file),"non destructive");}
        finally{File.Delete(file);}
        Check(Motion.Shape(0)==(120,34)&&Motion.Shape(0.22)==(60,56)&&Motion.Shape(1)==(404,254),"shape endpoints");
        for(int i=1;i<=120;i++){var shape=Motion.Shape(i/120.0);Check(shape.w>=59.99 && shape.w<=404.1 && shape.h>=33.99 && shape.h<=254.1,"bounds");}
    }
}

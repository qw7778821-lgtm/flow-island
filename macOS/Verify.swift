import AppKit
import AVFoundation
func icon(_ dir:String){
    for n in [16,32,128,256,512] {
        for scale in 1...2 {
            let pixels=n*scale
            let b=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState()
            let ctx=NSGraphicsContext(bitmapImageRep:b)!
            NSGraphicsContext.current=ctx
            let v=CGFloat(pixels)/1024
            ctx.cgContext.scaleBy(x:v,y:v)
            let plate=NSBezierPath(roundedRect:R(x:100,y:100,width:824,height:824),xRadius:190,yRadius:190)
            NSGradient(starting:color(0x344354),ending:color(0x091116))?.draw(in:plate,angle:-65)
            ctx.cgContext.translateBy(x:512,y:512)
            ctx.cgContext.rotate(by:0.24)
            for i in (0..<24).reversed(){
                let f=CGFloat(i)
                let o=NSBezierPath(roundedRect:R(x:-284-f*2,y:-125-f*2,width:568+4*f,height:250+4*f),xRadius:125+f*2,yRadius:125+f*2)
                color(0x49f9d2,0.022).setFill();o.fill()
            }
            pill(R(x:-283,y:-126,width:566,height:252),color(0x060c0f))
            orbit(-141,0,128,0.83)
            for (i,h) in [52,112,152,84,40].enumerated(){pill(R(x:6+CGFloat(i)*42,y:-CGFloat(h)/2,width:23,height:CGFloat(h)),.white)}
            NSGraphicsContext.restoreGraphicsState()
            let suffix=scale==2 ? "@2x":""
            try! b.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dir).appendingPathComponent("icon_\(n)x\(n)\(suffix).png"))
        }
    }
}
extension Controller {
    func verify(){
        let base=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("proof")
        try! FileManager.default.createDirectory(at:base,withIntermediateDirectories:true)
        func snap(_ name:String){
            glass.layoutSubtreeIfNeeded();view.displayIfNeeded()
            let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:base.appendingPathComponent(name+".png"))
        }
        func check(_ value:Bool,_ what:String){
            if !value {print("FAILED",what);exit(1)}
            print("OK",what);fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3){ [self] in
            print("frame",panel.frame,view.bounds,"battery",data.power.text,"power",data.power.detail)
            check(hotKey != nil,"registered")
            check(view.bounds.width==90 && view.bounds.height<=28,"compact")
            print("status",anchorRect,anchor.frame,"app count",hub.items.count)
            check(!panel.isVisible,"no compact overlay")
            check(hub.items.count>0,"application discovery")
            check(anchorRect.width>0,"menu slot")
            snap("compact")
            let original=panel.frame
            let size=geometry.orb
            frame(R(origin:original.origin,size:geometry.idle));snap("idle")
            let originalPower=data.power
            let originalRadio=radioStatus.reading
            for (i,db) in [-82,-71,-62,-40].enumerated(){
                radioStatus.reading = .measure(power:true,rssi:db,rate:100,routed:true)
                check(radioStatus.reading == .linked(i+1),"signal strength "+String(i+1))
                data.power=Power(level:[15,43,75,100][i])
                view.needsDisplay=true;snap("signal"+String(i+1))
            }
            check(RadioReading.measure(power:false,rssi:-34,rate:600,routed:true) == .off,"radio off")
            check(RadioReading.measure(power:true,rssi:0,rate:0,routed:false) == .disconnected,"not associated")
            check(RadioReading.measure(power:true,rssi:0,rate:100,routed:true) == .linked(nil),"unknown strength")
            radioStatus.reading = .measure(power:true,rssi:-60,rate:150,routed:true,expensive:true)
            check(radioStatus.reading == .hotspot(3) && NSImage(systemSymbolName:"personalhotspot",accessibilityDescription:nil) != nil,"hotspot glyph and strength")
            view.needsDisplay=true;snap("hotspot")
            check(RadioReading.measure(power:true,rssi:-60,rate:150,routed:true) == .linked(3),"return to wifi")
            check(RadioReading.measure(power:false,rssi:-60,rate:150,routed:true,expensive:true) == .off,"radio off overrides costly path")
            radioStatus.reading = .off;view.needsDisplay=true;snap("radioOff")
            radioStatus.reading = .linked(3)
            for level in [0,15,53,82,100] {
                data.power=Power(level:level,plugged:level==82,charging:level==82)
                view.needsDisplay=true;snap("battery"+String(level))
                check(view.bounds.size==geometry.idle && view.targets.isEmpty,"idle battery "+String(level))
            }
            data.power=originalPower;radioStatus.reading=originalRadio
            let curve=IslandMorph(a:geometry.idle,b:NSSize(width:404,height:254),orb:geometry.orb)
            let profile=(0...24).map{curve.size(Double($0)/24)}
            check(zip(profile.dropFirst(),profile).allSatisfy{$0 != $1},"no repeated keyframes")
            check(curve.size(0.22)==geometry.orb && curve.size(0.221).height>curve.size(0.219).height,"continuous orb passage")
            check(!working && geometry.idle.width/geometry.idle.height>3,"idle pill")
            busy=true
            frame(R(origin:original.origin,size:size));snap("lens")
            check(working && size.width/size.height<1.16,"working orb")
            busy=false
            check(IslandGeometry.radius(size)==size.height/2,"compact tangent ends")
            frame(original)
            enableShelf(true)
            check(divider != nil,"divider created")
            if !auto {enter();check(openWork==nil,"no hover open")}
            open()
            if !auto {leave();check(closeWork==nil,"manual stays open")}
            DispatchQueue.main.asyncAfter(deadline:.now()+0.9){[self] in
                print("Opened",panel.frame,glass.bounds,view.bounds,"state",expanded);check(abs(view.bounds.width-404)<1 && abs(view.bounds.height-254)<1,"open")
                for p in Page.allCases {select(p);snap("page\(p.rawValue)")}
                select(.hub);snap("hub")
                check(panel.frame.maxY<=display!.visibleFrame.maxY,"does not cover menu bar")
                check(view.targets.contains{$0.name=="聚焦搜索"} && view.targets.contains{$0.name=="日历"},"system and date shortcuts")
                let corner=IslandGeometry.radius(view.bounds.size)
                check(IslandGeometry.control(0).midX==corner && IslandGeometry.control(0).midY==corner && IslandGeometry.control(7).midX==view.bounds.width-corner,"concentric outer controls")
                check(view.targets.contains{$0.name.contains("省电模式")},"power shortcut")
                check(view.targets.allSatisfy{a in view.targets.allSatisfy{b in a.rect==b.rect || !a.rect.intersects(b.rect)}},"separate hub controls")
                check(view.appRects.count==min(6,hub.items.count),"visible shortcuts")
                for (i,link) in Quick.links.enumerated() {
                    view.targets.first{$0.name==link.0}?.run()
                    snap("detail"+String(i))
                    check(quick.index==i && expanded && view.targets.contains{$0.name=="打开系统设置"},"inline "+link.0)
                    view.targets.first{$0.name=="返回常用"}?.run()
                    snap("hub")
                    check(quick.index==nil && view.appRects.count>0,"back "+link.0)
                }
                if let capture=ProcessInfo.processInfo.environment["FLOW_CAPTURE"] {
                    let r=panel.frame
                    let y=display!.frame.maxY-r.maxY
                    let proc=Process()
                    proc.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
                    proc.arguments=["-x","-R"+String(Int(r.minX)-10)+",0,424,"+String(Int(y+r.height)+12),capture]
                    try? proc.run();proc.waitUntilExit()
                }
                check(divider?.button?.window != nil,"divider has menu slot")
                let extra=NSStatusBar.system.statusItem(withLength:36)
                extra.button?.title="Test"
                if ProcessInfo.processInfo.environment["FOLD_TEST"] != nil {
                    func captureTest(_ file:String){
                        RunLoop.current.run(until:Date().addingTimeInterval(0.45))
                        let proc=Process()
                        proc.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
                        proc.arguments=["-x","-R320,0,480,31",file]
                        try? proc.run();proc.waitUntilExit()
                    }
                    captureTest("line.png");foldShelf()
                    captureTest("folded.png")
                    check(folded,"shelf closed")
                    if folded {foldShelf()};captureTest("unfold.png")
                }
                NSStatusBar.system.removeStatusItem(extra);enableShelf(false)
                check(!folded && divider==nil,"divider reset")
                let temp=base.appendingPathComponent(UUID().uuidString)
                try! FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
                let bytes=try! Data(contentsOf:base.appendingPathComponent("signal4.png"))
                let old=temp.appendingPathComponent("Screenshot 2026-12-26 at 21.30.00.png")
                try! bytes.write(to:old)
                shots.start(folder:temp)
                RunLoop.current.run(until:Date().addingTimeInterval(0.08))
                let shot=temp.appendingPathComponent("截屏2026-12-27 01.08.14.png")
                let ordinary=temp.appendingPathComponent("photo.png")
                try! bytes.write(to:ordinary)
                try! bytes.write(to:shot,options:.atomic)
                DispatchQueue.main.asyncAfter(deadline:.now()+1.4){ [self] in
                check(shots.items.count==1 && shots.items.first?.file.lastPathComponent==shot.lastPathComponent,"watch new screenshots only")
                shots.stop()
                let board=NSPasteboard.withUniqueName()
                let recent=shots.items[0]
                check(shots.copy(recent,to:board) && NSImage(pasteboard:board) != nil,"image copy on private pasteboard")
                board.releaseGlobally()
                shots.add(recent)
                check(shots.items.count==1,"image deduplication")
                for n in 0..<13 {
                    let asset=base.appendingPathComponent("signal"+String(1+n%4)+".png")
                    let copy=temp.appendingPathComponent("Screenshot 2026-12-27 at 01.10."+String(n)+".png")
                    try! FileManager.default.copyItem(at:asset,to:copy)
                    shots.add(Shot.load(copy)!)
                }
                check(shots.items.count==12,"image shelf bound")
                select(.notes);snap("screenshots")
                check(view.targets.filter{$0.name.hasPrefix("复制截图")}.count==3,"three thumbnail actions")
                view.targets.first{$0.name=="下一组"}?.run();check(shots.page==3,"image history page")
                shots.clear()
                RunLoop.current.run(until:Date().addingTimeInterval(0.55))
                check(shots.items.isEmpty && FileManager.default.fileExists(atPath:shot.path),"pause and clear preserve original")
                select(.hub)
                try? FileManager.default.removeItem(at:temp)
                check(!panel.hasShadow && !panel.isMovable && view.focusRingType == .none,"floating panel has no frame or system shadow")
                let f=base.appendingPathComponent("演示文本.txt")
                try! "Flow Island".write(to:f,atomically:true,encoding:.utf8)
                let pb=NSPasteboard.withUniqueName()
                pb.writeObjects([f as NSURL]);let dropped=view.urlsFromDrop(pb)
                check(dropped==[f],"file pasteboard decoding")
                pb.clearContents();pb.setString("草稿",forType:.string);data.takeText(pb)
                check(data.clips==["草稿"],"text shelf")
                pb.clearContents();pb.setString("private",forType:.string)
                pb.setString("1",forType:.init("org.nspasteboard.ConcealedType"));data.takeText(pb)
                check(data.clips==["草稿"],"concealed data ignored")
                pb.releaseGlobally();toast=nil
                data.add(dropped+[f]);check(data.files.count==1,"deduplicate")
                snap("files")
                view.targets.first{$0.name=="移除"}?.run()
                check(data.files.isEmpty && FileManager.default.fileExists(atPath:f.path),"remove reference")
                data.add([f])
                check(converter != nil,"embedded converter")
                let i=NSMenuItem();i.representedObject="zip";runTask(i)
                let length=TimeInterval(20)
                let end=Date().addingTimeInterval(length)
                Timer.scheduledTimer(withTimeInterval:0.25,repeats:true){[self] timer in
                    if busy && Date()<end {return}
                    timer.invalidate()
                    check(!busy && data.files.count==2 && data.files[0].pathExtension=="zip","zip worker")
                    snap("completed")
                    check(toast != nil && view.bounds.height==contentHeight+36 && view.targets.allSatisfy{$0.rect.maxY<=contentHeight-2},"message below controls")
                    data.files=[]
                    data.clock.deadline=Date().addingTimeInterval(-1);tick()
                    check(!data.clock.active,"completion")
                    data.clock.toggle();data.clock.toggle();check(data.clock.deadline==nil,"pause")
                    data.clock.reset()
                    let path=base.appendingPathComponent("silence.caf")
                    let fmt=AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
                    do {
                        let buf=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:44100)!
                        buf.frameLength=44100
                        buf.floatChannelData![0].initialize(repeating:0,count:44100)
                        let audio=try! AVAudioFile(forWriting:path,settings:fmt.settings)
                        try! audio.write(from:buf)
                    }
                    data.openTracks([path]);check(data.playing,"audio playback")
                    data.playPause();check(!data.playing,"audio pause")
                    toast=nil;outsideClick();layout(false)
                    check(!expanded && view.bounds.width==90,"return to compact")
                    print("PASS");exit(0)
                }
                }
            }
        }
    }
}

final class MotionProbe:NSObject {
    weak var owner:Controller?
    var anchorError:CGFloat=0
    var samples=[Double](),widths=Set<Int>(),orbFrames=0
    @objc func sample(_ link:CADisplayLink){
        guard let path=owner?.root.layer?.mask?.presentation()?.bounds else{return}
        if let c=owner,let mask=c.root.layer?.mask?.presentation() {
            anchorError=max(anchorError,abs(mask.position.x-c.root.bounds.midX),abs(mask.position.y-c.root.bounds.maxY))
        }
        if let size=owner?.geometry.orb,abs(path.width-size.width)<5 && abs(path.height-size.height)<6 {orbFrames+=1}
        samples.append(CACurrentMediaTime())
        widths.insert(Int(path.width*10))
    }
    func report(_ stage:String){
        let gaps=zip(samples.dropFirst(),samples).map{($0-$1)*1000}
        print(stage,"frame",owner!.panel.frame,"display ticks",samples.count,"distinct widths",widths.count,"max interval ms",gaps.max() ?? 0)
        print("orb samples",orbFrames,"anchor drift",anchorError);if anchorError>0.5 {exit(4)};fflush(stdout);if widths.count<4 || orbFrames==0 {exit(3)};samples=[];widths=[];orbFrames=0
    }
}
extension Controller {
    func motionCheck(){
        let probe=MotionProbe();probe.owner=self
        let link=display!.displayLink(target:probe,selector:#selector(MotionProbe.sample(_:)))
        link.add(to:.main,forMode:.common)
        pinned=true
        let s=display!
        expanded=true
        let b=target(s),size=geometry.idle,a=R(x:b.midX-size.width/2,y:b.maxY-size.height,width:size.width,height:size.height)
        let opening=IslandMorph(a:a.size,b:b.size,orb:geometry.orb)
        let closing=IslandMorph(a:b.size,b:a.size,orb:geometry.orb)
        var worst=0.0
        for i in 0...1000 {
            let x=opening.size(Double(i)/1000)
            let y=closing.size(closing.nearest(x))
            worst=max(worst,hypot(x.width-y.width,x.height-y.height))
        }
        print("Reverse curve max error (pt)",worst)
        guard worst<0.02 else{exit(8)}
        frame(a);panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4){[self] in
            morph(a,b,false)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.8){[self] in
                probe.report("expand")
                guard panel.frame==b,animation==nil else{exit(1)}
                expanded=false;morph(b,a,false)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.7){[self] in
                    probe.report("collapse");link.invalidate()
                    guard panel.frame==a,animation==nil,root.layer?.mask==nil else{exit(2)}
                    print("PASS motion endpoints")
                    expanded=true;morph(a,b,false)
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.145){[self] in
                        guard let live=root.layer?.mask?.presentation()?.bounds.size,let prior=travel else{exit(5)}
                        let back=IslandMorph(a:b.size,b:a.size,orb:geometry.orb)
                        let step=back.nearest(live)
                        guard step>0 && step<1 else{exit(6)}
                        let r=R(x:a.midX-live.width/2,y:a.maxY-live.height,width:live.width,height:live.height)
                        animation=nil;finishMorph();expanded=false
                        morph(r,a,false,prior:prior)
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5){[self] in
                            guard panel.frame==a,animation==nil,root.layer?.mask==nil,travel==nil,phaseLayer==nil else {exit(7)}
                            print("PASS interrupted return",step);exit(0)
                        }
                    }
                }
            }
        }
    }
}

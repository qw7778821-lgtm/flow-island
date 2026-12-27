import AppKit

typealias R = NSRect
func color(_ rgb:Int,_ alpha:CGFloat=1)->NSColor {
    NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:alpha)
}
let mint=color(0x9debd7), ink=color(0x0c1818), soft=color(0xacb2ba)
func pill(_ rect:R,_ fill:NSColor,_ radius:CGFloat?=nil){
    let r=radius ?? rect.height/2
    fill.setFill();NSBezierPath(roundedRect:rect,xRadius:r,yRadius:r).fill()
}
func label(_ text:String,_ frame:R,_ size:CGFloat,_ weight:NSFont.Weight = .medium,_ shade:NSColor = .white,_ alignment:NSTextAlignment = .center,_ mono:Bool=false){
    let style=NSMutableParagraphStyle(); style.alignment=alignment; style.lineBreakMode = .byTruncatingTail
    let f=mono ? NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight) : NSFont.systemFont(ofSize:size,weight:weight)
    let h=ceil(f.ascender-f.descender+f.leading)
    (text as NSString).draw(in:R(x:frame.minX,y:frame.midY-h/2,width:frame.width,height:h+2),withAttributes:[.font:f,.foregroundColor:shade,.paragraphStyle:style])
}
func glyph(_ name:String,_ r:R,_ size:CGFloat,_ col:NSColor = .white){
    guard let s=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:.semibold).applying(.init(paletteColors:[col]))) else{return}
    s.draw(in:R(x:r.midX-s.size.width/2,y:r.midY-s.size.height/2,width:s.size.width,height:s.size.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
}
func orbit(_ x:CGFloat,_ y:CGFloat,_ diameter:CGFloat,_ fraction:CGFloat=1,_ tint:NSColor=mint){
    let r=diameter/2,pt=NSPoint(x:x,y:y),thick=max(1.7,diameter*0.063)
    let track=NSBezierPath(ovalIn:R(x:x-r,y:y-r,width:diameter,height:diameter))
    track.lineWidth=thick;color(0xffffff,0.14).setStroke();track.stroke()
    if fraction>0 {
        let a=NSBezierPath()
        a.appendArc(withCenter:pt,radius:r,startAngle:-90,endAngle:-90+359.97*fraction,clockwise:false)
        a.lineWidth=thick;a.lineCapStyle = .round;tint.setStroke();a.stroke()
    }
}
struct Target {
    var rect:R, name:String, url:URL?, run:()->Void
}
final class IslandView:NSView, NSDraggingSource {
    weak var owner:Controller!
    var data:Model {owner.data}
    var targets=[Target](), hover:NSPoint?, down:Target?, origin=NSPoint.zero
    var appRects=[(R,Favorite)]()

    func transition(from:Page,to:Page){
        if from != to {dissolve()}
    }
    func dissolve(){
        guard !owner.testing,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        let fade=CATransition();fade.type = .fade;fade.duration=0.16
        layer?.add(fade,forKey:"surface")
    }
    var dragOver=false, outgoing=false
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    func hit(_ rect:R,_ title:String,_ file:URL?=nil,_ fn:@escaping ()->Void){
        targets.append(Target(rect:rect,name:title,url:file,run:fn))
    }
    func hot(_ r:R)->Bool {hover.map{r.contains($0)} ?? false}
    func button(_ r:R,_ title:String,_ icon:String="",_ accent:Bool=false,_ fn:@escaping ()->Void){
        pill(r,accent ? (hot(r) ? .white:mint):color(0xffffff,hot(r) ? 0.20:0.091))
        if icon.isEmpty {label(title,r,13,.semibold,accent ? ink:.white)}
        else {glyph(icon,r,14,accent ? ink:.white)}
        hit(r,title,nil,fn)
    }
    override func draw(_ dirtyRect:NSRect){
        targets=[];appRects=[]
        guard bounds.width>0, let owner else{return}
        let w=bounds.width,h=bounds.height
        let path=IslandGeometry.outline(bounds)
        NSGraphicsContext.saveGraphicsState();path.addClip()
        if h<=42 && owner.toast==nil {
            NSColor.black.setFill();path.fill()
            drawStatusMark()
            NSGraphicsContext.restoreGraphicsState()
            return
        }
        Self.lens(path,bounds)
        if h<74 {
            if let toast=owner.toast {
                label(toast,bounds.insetBy(dx:9,dy:0),12,.semibold)
            } else {compact(w,h)}
        } else if w>290 {
            if dragOver {
                orbit(w/2,h/2-23,48,1);glyph("arrow.down",R(x:0,y:h/2-44,width:w,height:42),19,mint)
                label("松手，暂存在这里",R(x:0,y:h/2+12,width:w,height:28),17,.semibold)
            } else {
                let state=data
                let nav=IslandGeometry.control(state.page.rawValue)
                let shape=NSBezierPath(ovalIn:nav)
                NSGradient(starting:color(0xffffff,0.21),ending:color(0xffffff,0.105))?.draw(in:shape,angle:90)
                let outline=NSBezierPath(ovalIn:nav.insetBy(dx:0.35,dy:0.35))
                color(0xffffff,0.21).setStroke();outline.lineWidth=0.65;outline.stroke()
                for p in Page.allCases {
                    let r=IslandGeometry.control(p.rawValue)
                    let chosen=p==state.page
                    if !chosen && hot(r){pill(r,color(0xffffff,0.095))}
                    glyph(p.icon,r,15,chosen ? .white : color(0xdbdce1))
                    hit(r,p.title){[weak self] in self?.owner.select(p)}
                }
                let pin=IslandGeometry.control(6),collapse=IslandGeometry.control(7)
                if !owner.shots.items.isEmpty && state.page != .notes {pill(R(x:237,y:20,width:5,height:5),mint)}
                if hot(pin) || owner.pinned {pill(pin,color(0xffffff,0.14))}
                glyph(owner.pinned ? "pin.fill":"pin",pin,13,owner.pinned ? mint:.white)
                hit(pin,"固定"){[weak self] in self?.owner.pin()}
                if hot(collapse){pill(collapse,color(0xffffff,0.14))}
                glyph("chevron.up",collapse,13)
                hit(collapse,"收起"){[weak self] in self?.owner.close()}
                if h>125 {
                    NSGraphicsContext.saveGraphicsState()
                    switch state.page {
                    case .hub: drawHub()
                    case .files: drawFiles()
                    case .focus: drawFocus()
                    case .audio: drawAudio()
                    case .notes: drawNotes()
                    case .energy: drawEnergy()
                    }
                    NSGraphicsContext.restoreGraphicsState()
                }
                if let message=owner.toast {
                    pill(R(x:16,y:owner.contentHeight-2,width:372,height:22),color(0x88d6ca,0.13))
                    label(message,R(x:24,y:owner.contentHeight-2,width:356,height:22),13,.semibold,mint)
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    func compact(_ w:CGFloat,_ h:CGFloat){
        let d=data
        if h>36 {
            let top=R(x:2,y:h*0.09,width:w-4,height:h*0.40)
            if owner.busy || owner.powerPending {
                glyph(owner.busy ? "arrow.triangle.2.circlepath":"leaf.fill",top,11)
            } else if d.clock.deadline != nil {
                label(d.clock.label,top,10,.semibold,.white,.center,true)
            } else if d.playing {
                glyph("waveform",top,12)
            }
        }
    }
    func drawFiles(){
        let d=data
        if d.files.isEmpty {
            let r=R(x:16,y:62,width:372,height:132)
            let outline=NSBezierPath(roundedRect:r,xRadius:18,yRadius:18)
            color(0xffffff,hot(r) ? 0.075:0.027).setFill();outline.fill()

            glyph("tray.and.arrow.down",R(x:0,y:73,width:404,height:34),30,mint)
            label("拖到这里，随时取走",R(x:0,y:112,width:404,height:27),17,.semibold)
            label("或点按选择文件",R(x:0,y:144,width:404,height:20),12,.regular,soft)
            hit(r,"选择文件"){[weak self] in self?.owner.pick(false)}
            return
        }
        let start=min(d.fileStart,max(0,d.files.count-1))
        for (j,f) in d.files.dropFirst(start).prefix(4).enumerated(){
            let x=18+CGFloat(j)*93,r=R(x:x,y:55,width:89,height:94)
            if hot(r){pill(r,color(0xffffff,0.08),13)}
            NSWorkspace.shared.icon(forFile:f.path).draw(in:R(x:x+22,y:68,width:45,height:45),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            label(f.lastPathComponent,R(x:x+4,y:115,width:81,height:23),11,.medium)
            let rm=R(x:x+67,y:55,width:21,height:21)
            glyph("xmark.circle",rm,12,hot(rm) ? .white:soft)
            hit(rm,"移除"){[weak self] in d.files.removeAll{$0==f};if d.fileStart>=d.files.count {d.fileStart=max(0,d.fileStart-4)};self?.needsDisplay=true}
            hit(r,f.lastPathComponent,f){[weak self] in self?.owner.reveal(f)}
        }
        button(R(x:16,y:158,width:36,height:36),"添加","plus"){[weak self] in self?.owner.pick(false)}
        if d.files.count>4 {button(R(x:60,y:158,width:51,height:36),"翻页","arrow.right"){[weak self] in d.fileStart=(start+4>=d.files.count ? 0:start+4);self?.needsDisplay=true}}
        button(R(x:119,y:158,width:74,height:36),"清空"){[weak self] in d.files=[];d.fileStart=0;self?.needsDisplay=true}
        button(R(x:201,y:158,width:187,height:36),"格式急救室  ·  \(d.files.count) 项","",true){[weak self] in self?.owner.convertMenu()}
    }
    func drawFocus(){
        let d=data, clock=d.clock
        orbit(88,125,106,CGFloat(clock.left)/CGFloat(clock.total))
        label(clock.label,R(x:30,y:103,width:116,height:30),25,.semibold,.white,.center,true)
        label(clock.deadline != nil ? "专注中":clock.active ? "已暂停":"准备专注",R(x:30,y:134,width:116,height:16),11,.medium,soft)
        if !clock.active {
            for (i,n) in [5,15,25,45].enumerated(){
                let r=R(x:174+CGFloat(i)*54,y:76,width:47,height:30)
                if clock.total==n*60 || hot(r){pill(r,color(0xffffff,0.13))}
                label("\(n)′",r,14,.semibold,clock.total==n*60 ? mint:soft)
                hit(r,"\(n) 分钟"){[weak self] in d.clock.reset(n);self?.needsDisplay=true}
            }
        }else {label(clock.deadline == nil ? "休息一下，再继续。":"收起后，进度留在岛上。",R(x:177,y:72,width:205,height:36),14,.medium,soft,.left)}
        button(R(x:174,y:126,width:157,height:43),clock.deadline != nil ? "暂停":clock.active ? "继续":"开始专注","",true){[weak self] in d.clock.toggle();self?.owner.refresh()}
        button(R(x:341,y:126,width:43,height:43),"重置","arrow.counterclockwise"){[weak self] in d.clock.reset();self?.owner.refresh()}
    }
    func drawAudio(){
        let d=data
        let art=R(x:22,y:65,width:111,height:119)
        NSGradient(starting:color(0x376361),ending:color(0x14202c))?.draw(in:NSBezierPath(roundedRect:art,xRadius:20,yRadius:20),angle:63)
        for i in 0..<12 {
            let r=CGFloat(9+i*3)
            let a=NSBezierPath(ovalIn:R(x:77-r,y:124-r,width:r*2,height:r*2))
            color(0xabfce0,0.15+0.04*CGFloat(i)).setStroke();a.lineWidth=1;a.stroke()
        }
        pill(R(x:71,y:118,width:12,height:12),mint)
        label(d.player == nil ? "系统播放" : d.name,R(x:155,y:63,width:187,height:28),17,.semibold,.white,.left)
        button(R(x:354,y:61,width:29,height:29),"打开音乐","plus"){[weak self] in self?.owner.pick(true)}
        if let p=d.player {
            let stop=R(x:26,y:149,width:103,height:31)
            pill(stop,color(0x000000,0.65));label("返回系统控制",stop,11,.medium)
            hit(stop,"停止本地音乐"){[weak self] in p.stop();d.player=nil;d.playlist=[];self?.owner.refresh()}
            let ratio=CGFloat(p.currentTime/max(0.01,p.duration))
            pill(R(x:156,y:105,width:223,height:4),color(0xffffff,0.2))
            pill(R(x:156,y:105,width:max(4,223*ratio),height:4),mint)
            hit(R(x:155,y:96,width:225,height:22),"定位"){[weak self] in if let x=self?.hover?.x {p.currentTime=p.duration*Double(max(0,min(1,(x-156)/223)));self?.needsDisplay=true}}
            button(R(x:193,y:137,width:34,height:34),"上一首","backward.fill"){d.move(-1)}
            button(R(x:245,y:132,width:44,height:44),"播放暂停",p.isPlaying ? "pause.fill":"play.fill",true){d.playPause()}
            button(R(x:307,y:137,width:34,height:34),"下一首","forward.fill"){d.move(1)}
        }else {
            label("控制媒体键   ·   ＋ 打开本地音乐",R(x:156,y:95,width:234,height:22),12,.regular,soft,.left)
            button(R(x:193,y:137,width:34,height:34),"上一首","backward.fill"){[weak self] in self?.owner.mediaKey(18)}
            button(R(x:245,y:132,width:44,height:44),"播放或暂停","playpause.fill",true){[weak self] in self?.owner.mediaKey(16)}
            button(R(x:307,y:137,width:34,height:34),"下一首","forward.fill"){[weak self] in self?.owner.mediaKey(17)}
        }
    }
    func drawEnergy(){
        let p=data.power
        orbit(86,123,108,CGFloat(p.level)/100,p.level<20 ? .systemOrange:mint)
        label(p.text,R(x:28,y:104,width:116,height:38),26,.semibold,.white,.center,true)
        label(p.detail,R(x:170,y:75,width:223,height:32),18,.semibold,.white,.left)
        label(ProcessInfo.processInfo.isLowPowerModeEnabled ? "低电量模式已开启":"标准电源模式",R(x:170,y:108,width:220,height:23),13,.medium,soft,.left)
        powerButton(R(x:170,y:146,width:138,height:33),false)
        button(R(x:318,y:146,width:48,height:33),"打开电池设置","gearshape"){if let url=URL(string:"x-apple.systempreferences:com.apple.Battery-Settings.extension"){NSWorkspace.shared.open(url)}}
    }
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        for t in trackingAreas {removeTrackingArea(t)}
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.inVisibleRect,.mouseEnteredAndExited,.mouseMoved,.activeAlways,.enabledDuringMouseDrag],owner:self,userInfo:nil))
    }
    override func mouseEntered(with e:NSEvent){owner.enter()}
    override func mouseExited(with e:NSEvent){hover=nil;needsDisplay=true;owner.leave()}
    override func mouseMoved(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        let old=hover.flatMap{v in targets.first{$0.rect.contains(v)}?.name}
        hover=p
        let new=targets.first{$0.rect.contains(p)}?.name
        if old != new {needsDisplay=true; toolTip=new}
        if new != nil || !owner.expanded {NSCursor.pointingHand.set()} else {NSCursor.arrow.set()}
    }
    override func mouseDown(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil);hover=p;origin=p
        guard owner.expanded else {
            if owner.animation==nil {owner.toggle()}
            else if let mask=owner.root.layer?.mask?.presentation() {
                let rect=R(x:bounds.midX-mask.bounds.width/2,y:0,width:mask.bounds.width,height:mask.bounds.height)
                if IslandGeometry.outline(rect).contains(p) {owner.toggle()}
            }
            return
        }
        if owner.animation != nil {down=nil;return}
        down=targets.first{$0.rect.contains(p)}
    }
    override func mouseUp(with e:NSEvent){
        let p=convert(e.locationInWindow,from:nil)
        if let target=down,target.rect.contains(p){down=nil;target.run()}
        down=nil
    }
    override func scrollWheel(with e:NSEvent){
        guard owner.quick.index==nil,data.page == .hub,owner.hub.items.count>6,abs(e.scrollingDeltaX)>abs(e.scrollingDeltaY) else{return}
        if e.phase == .began || (!e.hasPreciseScrollingDeltas && e.momentumPhase.isEmpty){
            let groups=(owner.hub.items.count+5)/6
            owner.hub.start=6*((owner.hub.start/6+(e.scrollingDeltaX<0 ? 1:-1)+groups)%groups)
            hover=nil;needsDisplay=true
        }
    }
    override func rightMouseDown(with e:NSEvent){
        let pt=convert(e.locationInWindow,from:nil)
        if let (_,app)=appRects.first(where:{$0.0.contains(pt)}) {owner.appMenu(app,e)}
        else {owner.options(e)}
    }
    override func keyDown(with e:NSEvent){if e.keyCode==53 {if owner.quick.index != nil {owner.submenu(nil)} else {owner.close()}}else{super.keyDown(with:e)}}
    override func mouseDragged(with e:NSEvent){
        guard let f=down?.url else{return}
        let p=convert(e.locationInWindow,from:nil)
        guard hypot(p.x-origin.x,p.y-origin.y)>4 else{return}
        guard FileManager.default.fileExists(atPath:f.path) else {owner.show("原文件已移动或删除");return}
        let item=NSDraggingItem(pasteboardWriter:f as NSURL)
        item.setDraggingFrame(R(x:p.x-24,y:p.y-24,width:48,height:48),contents:NSWorkspace.shared.icon(forFile:f.path))
        outgoing=true;down=nil;beginDraggingSession(with:[item],event:e,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
    func draggingSession(_ session:NSDraggingSession,endedAt screenPoint:NSPoint,operation:NSDragOperation){outgoing=false;owner.leave()}
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{
        guard !outgoing,sender.draggingPasteboard.canReadObject(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) else{return []}
        dragOver=true;owner.open();needsDisplay=true;return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation{dragOver ? .copy:[]}
    override func draggingExited(_ sender:NSDraggingInfo?){dragOver=false;needsDisplay=true;owner.leave()}
    func urlsFromDrop(_ pb:NSPasteboard)->[URL] {
        pb.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        dragOver=false;needsDisplay=true
        let urls=urlsFromDrop(sender.draggingPasteboard)
        guard !urls.isEmpty else{return false}
        data.add(urls);owner.leave();return true
    }
}

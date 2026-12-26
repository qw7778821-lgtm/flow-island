import AppKit
import ApplicationServices

struct Favorite {
    let url:URL, icon:NSImage, name:String, bundleID:String?
    init(_ path:String){
        url=URL(fileURLWithPath:path)
        bundleID=Bundle(url:url)?.bundleIdentifier
        icon=NSWorkspace.shared.icon(forFile:path)
        name=FileManager.default.displayName(atPath:path).replacingOccurrences(of:".app",with:"")
    }
}
final class Hub {
    var items=[Favorite]()
    var start=0
    var running=Set<String>()
    func refreshRunning(){running=Set(NSWorkspace.shared.runningApplications.compactMap{$0.bundleURL?.path})}
    let defaults=UserDefaults.standard
    init(){
        let ids=["com.apple.Safari","com.apple.Notes","com.apple.iCal","com.apple.Music","com.apple.Preview","com.apple.calculator","com.apple.TextEdit","com.apple.systempreferences"]
        let stored=CommandLine.arguments.contains("--verify") ? nil:defaults.stringArray(forKey:"dockPaths")
        let paths=stored ?? ids.compactMap{ id in
            let app=NSRunningApplication.runningApplications(withBundleIdentifier:id).first?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)
            guard var url=app else{return nil}
            while url.deletingLastPathComponent().path.contains(".app/") {url=url.deletingLastPathComponent()}
            return url.path
        }
        items=paths.filter{FileManager.default.fileExists(atPath:$0)}.map(Favorite.init)
    }
    func save(){defaults.set(items.map{$0.url.path},forKey:"dockPaths")}
    func pin(_ url:URL){
        guard url.pathExtension.lowercased()=="app",Bundle(url:url)?.bundleIdentifier != nil else{return}
        items.removeAll{$0.url.path==url.path};items.insert(Favorite(url.path),at:0);start=0;save()
    }
    func remove(_ item:Favorite){
        items.removeAll{$0.url==item.url}
        if start>=items.count {start=max(0,start-6)}
        save()
    }
}
final class Anchor:NSView {
    weak var owner:Controller?
    override var isFlipped:Bool {true}
    var over=false
    override func draw(_ rect:NSRect){
        guard let c=owner else{return}
        let d=c.data,y=bounds.midY,x=bounds.midX
        let r=R(x:1,y:y-10,width:bounds.width-2,height:20)
        pill(r,color(0x080a0e,over ? 0.97:0.85))
        if c.folded {
            glyph("chevron.left",R(x:x-17,y:y-10,width:13,height:20),9,mint)
            glyph("ellipsis",R(x:x-3,y:y-10,width:21,height:20),11)
        } else if d.clock.active {label(d.clock.label,r,11,.semibold,mint,.center,true)}
        else if !d.files.isEmpty {
            glyph("tray.full.fill",R(x:x-19,y:y-8,width:18,height:16),10,mint)
            label(String(d.files.count),R(x:x,y:y-8,width:19,height:16),11,.semibold)
        } else {
            orbit(x-11,y,10,CGFloat(max(1,d.power.level))/100,d.power.level<20 ? .systemOrange:mint)
            for (i,h) in (d.playing ? [9,6,12,7]:[4,9,12,6]).enumerated(){
                let height=CGFloat(h)
                pill(R(x:x+1+CGFloat(i)*3.8,y:y-height/2,width:2.35,height:height),.white)
            }
        }
    }
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach{removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.inVisibleRect,.mouseEnteredAndExited,.activeAlways,.enabledDuringMouseDrag],owner:self,userInfo:nil))
    }
    override func mouseEntered(with event:NSEvent){over=true;needsDisplay=true;if owner?.folded != true {owner?.enter()}}
    override func mouseExited(with event:NSEvent){over=false;needsDisplay=true;owner?.leave()}
    override func mouseDown(with event:NSEvent){
        if event.modifierFlags.contains(.command){super.mouseDown(with:event);return}
        if owner?.folded==true {owner?.foldShelf();return}
        owner?.toggle()
    }
    override func rightMouseDown(with event:NSEvent){owner?.settingsMenu(self,event)}
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        guard let c=owner,!c.view.outgoing else{return []}
        c.open();c.select(.files);return .copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool{
        guard let c=owner else{return false}
        let urls=c.view.urlsFromDrop(sender.draggingPasteboard)
        if urls.isEmpty {return false}
        c.data.add(urls);return true
    }
}
extension Controller {
    func installAnchor(){
        status=NSStatusBar.system.statusItem(withLength:54)
        if !testing {status.autosaveName="Flow.Inlet"}
        guard let b=status.button else{return}
        b.target=self;b.action=#selector(anchorPress)
        b.sendAction(on:[.leftMouseUp,.rightMouseUp])
        b.setAccessibilityLabel("Flow Island 灵动岛")
        anchor.owner=self;anchor.frame=b.bounds
        anchor.autoresizingMask=[.width,.height]
        anchor.registerForDraggedTypes([.fileURL]);b.addSubview(anchor)
        anchor.toolTip="Flow Island   ·   右键设置"
    }
    @objc func anchorPress(){
        if let e=NSApp.currentEvent,e.type == .rightMouseUp {settingsMenu(anchor,e)}
        else {toggle()}
    }
    func settingsMenu(_ from:NSView,_ e:NSEvent) {
        let m=NSMenu();menuNeedsUpdate(m);choosing=true
        NSMenu.popUpContextMenu(m,with:e,for:from)
        choosing=false;leave()
    }
    var anchorRect:R {
        guard let b=status?.button,let win=b.window else{return .zero}
        return win.convertToScreen(b.convert(b.bounds,to:nil))
    }
    func pickApp(){
        choosing=true
        let p=NSOpenPanel()
        p.directoryURL=URL(fileURLWithPath:"/Applications");p.allowedContentTypes=[.application]
        p.canChooseDirectories=false;p.allowsMultipleSelection=true;p.prompt="加入常用"
        panel.orderOut(nil);NSApp.activate(ignoringOtherApps:true)
        if p.runModal() == .OK {for url in p.urls.reversed(){hub.pin(url)}}
        choosing=false;layout(false);select(.hub)
    }
    func start(_ favorite:Favorite){
        close()
        NSWorkspace.shared.openApplication(at:favorite.url,configuration:NSWorkspace.OpenConfiguration()){[weak self] _,err in
            if err != nil {DispatchQueue.main.async{self?.show("无法打开，请重新添加应用")}}
        }
    }
    func nativeMenu(_ app:Favorite){
        guard let running=NSWorkspace.shared.runningApplications.first(where:{$0.bundleURL?.path==app.url.path}) else {show("请先打开该应用");return}
        guard AXIsProcessTrusted() else {
            let options=["AXTrustedCheckOptionPrompt":true] as CFDictionary
            _=AXIsProcessTrustedWithOptions(options)
            show("唤出原菜单需允许辅助功能");return
        }
        let target=AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(target,0.45)
        var bar:CFTypeRef?,children:CFTypeRef?
        guard AXUIElementCopyAttributeValue(target,kAXExtrasMenuBarAttribute as CFString,&bar) == .success, let bar, CFGetTypeID(bar)==AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(bar as! AXUIElement,kAXChildrenAttribute as CFString,&children) == .success,
              let items=children as? [AXUIElement],let item=items.first else{show("该应用未提供可访问菜单");return}
        var actions:CFArray?
        guard AXUIElementCopyActionNames(item,&actions) == .success, let supported=actions as? [String],supported.contains(kAXShowMenuAction as String) else {show("该应用未提供显示菜单操作");return}
        close()
        DispatchQueue.global(qos:.userInitiated).async {
            if AXUIElementPerformAction(item,kAXShowMenuAction as CFString) != .success {DispatchQueue.main.async {self.show("请使用该应用原菜单")}}
        }
    }
    func appMenu(_ item:Favorite,_ e:NSEvent){
        let m=NSMenu()
        for title in ["打开应用","显示原菜单…","移到首位","从岛上移除"] {
            let i=m.addItem(withTitle:title,action:#selector(appChoice(_:)),keyEquivalent:"")
            i.target=self;i.representedObject=item
        }
        choosing=true;NSMenu.popUpContextMenu(m,with:e,for:view);choosing=false;leave()
    }
    @objc func appChoice(_ i:NSMenuItem){
        guard let f=i.representedObject as? Favorite else{return}
        switch i.title {
        case "打开应用":start(f)
        case "显示原菜单…":nativeMenu(f)
        case "移到首位":hub.pin(f.url)
        default:hub.remove(f)
        }
        view.needsDisplay=true
    }
    func settings(_ pane:String){
        if let u=URL(string:"x-apple.systempreferences:"+pane) {close();NSWorkspace.shared.open(u)}
    }
}
extension IslandView {
    func drawHub(){
        if let index=owner.quick.index {drawQuick(index);return}
        drawStatusStrip()
        let hub=owner.hub
        let visible=hub.items.dropFirst(hub.start).prefix(6)
        let activePaths=hub.running
        for (j,item) in visible.enumerated(){
            let x=CGFloat(22+j*61),r=R(x:x,y:63,width:55,height:66)
            let size:CGFloat=hot(r) ? 55:49
            let y:CGFloat=hot(r) ? 86:89
            item.icon.draw(in:R(x:r.midX-size/2,y:y-size/2,width:size,height:size),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
            if hot(r){label(item.name,R(x:x-6,y:114,width:67,height:17),10,.medium)}
            else if activePaths.contains(item.url.path) {
                pill(R(x:r.midX-2,y:119,width:4,height:4),color(0xffffff,0.75))
            }
            appRects.append((r,item))
            hit(r,item.name){[weak self] in self?.owner.start(item)}
        }
        if visible.count<6 {
            let r=R(x:28+CGFloat(visible.count)*61,y:70,width:42,height:42)
            button(r,"添加应用","plus"){[weak self] in self?.owner.pickApp()}
        }
        pill(R(x:26,y:138,width:352,height:0.5),color(0xffffff,0.24))
        let links=Quick.links
        for (i,triple) in links.enumerated(){
            let r=R(x:IslandGeometry.control(i).minX,y:150,width:36,height:36)
            if hot(r){pill(r,color(0xffffff,0.16))}
            var symbol=triple.1
            if i==0,case .hotspot=owner.radioStatus.reading {symbol="personalhotspot"}
            glyph(symbol,r,16,hot(r) ? .white:color(0xe5e7ee))
            hit(r,triple.0){[weak self] in self?.owner.submenu(i)}
        }
        powerButton(R(x:256,y:150,width:36,height:36),true)
        let add=R(x:304,y:150,width:36,height:36)
        if hot(add){pill(add,color(0xffffff,0.13))}
        glyph("plus",add,15)
        hit(add,"添加应用"){[weak self] in self?.owner.pickApp()}
        if hub.items.count>6 {
            let r=R(x:352,y:150,width:36,height:36)
            pill(r,color(0xffffff,hot(r) ? 0.20:0.10))
            let count=min(4,1+(hub.items.count-1)/6)
            for i in 0..<count{
                let active=i==min(count-1,hub.start/6)
                pill(R(x:r.midX-2.5+CGFloat(i)*7-CGFloat(count-1)*3.5,y:r.midY-2.5,width:5,height:5),color(0xffffff,active ? 1:0.38))
            }
            hit(r,"下一组"){[weak self] in
                hub.start=hub.start+6>=hub.items.count ? 0:hub.start+6
                self?.hover=nil;self?.needsDisplay=true
            }
        }
    }
}

// The divider reserves menu space only while requested. It never mutates another app's defaults.
extension Controller {
    func enableShelf(_ enabled:Bool){
        if let item=divider {
            item.length=15
            NSStatusBar.system.removeStatusItem(item)
            divider=nil
        }
        folded=false
        if !testing {prefs.set(enabled,forKey:"dividerEnabled")}
        guard enabled else{return}
        let item=NSStatusBar.system.statusItem(withLength:15)
        if !testing {item.autosaveName="Flow.ShelfBoundary"}
        item.button?.title="│"
        item.button?.toolTip="⌘ 拖动排列，点按折叠左侧图标"
        item.button?.target=self;item.button?.action = #selector(foldShelf)
        divider=item
        if !testing {show("⌘ 拖图标到竖线左边，点竖线收起")}
    }
    @objc func foldShelf(){
        guard let d=divider,let window=d.button?.window else{return}
        if !folded && window.frame.midX>=anchorRect.midX {
            show("请把竖线拖到岛的左边");return
        }
        folded.toggle()
        let reserve=max(56,window.frame.maxX-(window.screen?.frame.minX ?? 0)-198)
        d.button?.title=folded ? "":"│"
        d.button?.isEnabled = !folded
        d.length=folded ? reserve:15
        anchor.needsDisplay=true
        if folded {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[weak self] in
                guard let self,self.folded else{return}
                if !NSScreen.screens.contains(where:{$0.frame.contains(self.anchorRect.origin)}) || window.frame.maxX>self.anchorRect.minX+8 {
                    self.foldShelf()
                }
            }
        }
    }
}

extension IslandView {
    func drawStatusStrip(){
        guard bounds.height>233 else {return}
        let now=Date()
        pill(R(x:26,y:198,width:352,height:0.5),color(0xffffff,0.18))
        let date=R(x:26,y:202,width:152,height:38)
        label(now.formatted(.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier:"zh_CN"))),date,13,.medium,.white,.left)
        hit(date,"日历"){[weak self] in self?.owner.close();NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Calendar.app"))}
        let hour=R(x:166,y:202,width:72,height:38)
        label(Self.shortTime(now),hour,15,.semibold,.white,.center,true)
        let user=R(x:241,y:202,width:36,height:38), search=R(x:286,y:202,width:36,height:38)
        for r in [user,search] where hot(r) {pill(r,color(0xffffff,0.13))}
        glyph("person.crop.circle",user,16)
        glyph("magnifyingglass",search,15)
        hit(user,"用户与群组"){[weak self] in self?.owner.settings("com.apple.Users-Groups-Settings.extension")}
        hit(search,"聚焦搜索"){[weak self] in self?.owner.close();NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Library/CoreServices/Spotlight.app"))}
        let power=R(x:324,y:202,width:54,height:38)
        label(data.power.text,power,13,.semibold,mint,.right,true)
        hit(power,"电池"){[weak self] in self?.owner.select(.energy)}
    }
    static func shortTime(_ now:Date)->String{
        let hm=Calendar.current.dateComponents([.hour,.minute],from:now)
        return String(format:"%02d:%02d",hm.hour ?? 0,hm.minute ?? 0)
    }
}

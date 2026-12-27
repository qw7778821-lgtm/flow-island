import AppKit
import Carbon
import UniformTypeIdentifiers
import IOKit.ps

func pressed(_ next:EventHandlerCallRef?,_ ev:EventRef?,_ ptr:UnsafeMutableRawPointer?) -> OSStatus {
    guard let ptr else{return noErr}
    let obj=Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue()
    DispatchQueue.main.async{obj.toggle()}
    return noErr
}
final class Floating:NSPanel {override var canBecomeKey:Bool {true}; override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }}
// Separate window identities prevent the desktop compositor from stretching
// the compact backing store over the expanded window on collapse.
final class IslandSurface {
    let panel=Floating(contentRect:R(x:0,y:0,width:90,height:22),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    let root=NSView(frame:.zero),view=IslandView(frame:.zero)
    var glass:NSView!
    func configure(_ owner:Controller){
        view.owner=owner;view.registerForDraggedTypes([.fileURL])
        panel.isReleasedWhenClosed=false;panel.isOpaque=false;panel.backgroundColor = .clear
        panel.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue-1)
        panel.becomesKeyOnlyIfNeeded=true;panel.hidesOnDeactivate=false;panel.isFloatingPanel=true;panel.hasShadow=false
        panel.animationBehavior = .none;panel.isMovable=false;panel.isMovableByWindowBackground=false
        panel.isRestorable=false;panel.isExcludedFromWindowsMenu=true
        view.focusRingType = .none;root.focusRingType = .none
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.acceptsMouseMovedEvents=true
        let appearance=NSAppearance(named:.darkAqua)
        panel.appearance=appearance
        // Use one surface for the material and a single clip for its silhouette.
        // Two native glass boundaries left a square hairline over bright wallpapers.
        let v=NSVisualEffectView()
        v.material = .hudWindow;v.blendingMode = .behindWindow;v.state = .active
        v.wantsLayer=true;v.focusRingType = .none;v.layer?.masksToBounds=true
        v.addSubview(view);glass=v
        root.wantsLayer=true;view.wantsLayer=true
        panel.contentView=root
        glass.frame=root.bounds;glass.autoresizingMask=[.width,.height]
        root.addSubview(glass)
        view.autoresizingMask=[.width,.height]
    }
}
final class Controller:NSObject,NSApplicationDelegate,NSMenuDelegate {
    let data=Model(), prefs=UserDefaults.standard
    let expandedSurface=IslandSurface(),compactSurface=IslandSurface()
    lazy var surface=expandedSurface
    var panel:Floating {surface.panel}
    var view:IslandView {surface.view}
    var glass:NSView {surface.glass}
    var root:NSView {surface.root}
    let hub=Hub(),anchor=Anchor()
    var status:NSStatusItem!, expanded=false,pinned=false,hidden=false,choosing=false,busy=false
    var hotKey:EventHotKeyRef?,handler:EventHandlerRef?,toast:String?
    var openWork:DispatchWorkItem?,closeWork:DispatchWorkItem?,toastWork:DispatchWorkItem?
    let radioStatus=RadioStatus(), shots=ShotShelf()
    let quick=Quick()
    var animation:UUID?,motionGoal:R?,motionStart:NSSize?,travel:IslandMorph?
    var ticker:Timer?,source:CFRunLoopSource?,screen:NSScreen?
    var testing=false,folded=false
    var divider:NSStatusItem?
    let desktopTest=CommandLine.arguments.contains("--verify") && CommandLine.arguments.contains("--desktop-check")
    var solo:Bool { desktopTest || !testing && !prefs.bool(forKey:"disableSolo") }
    var lastStandalone=false
    // A temporary desktop/menu reveal must not switch an open floating island
    // to the status-item anchor. Invalidate when the actual screen changes.
    var heldDisplay:R?
    var heldInset:CGFloat=0
    var heldPanel:Bool { heldDisplay != nil && heldDisplay==display?.frame }
    func releasePlacement(){heldDisplay=nil}
    func holdPlacement(){
        guard !heldPanel,standalone,let s=display else{return}
        heldDisplay=s.frame
        heldInset=max(5,s.safeAreaInsets.top+5)
    }
    var modeMonitor:Timer?
    var standalone:Bool {
        guard solo,let s=display else{return false}
        if desktopTest || heldPanel {return true}
        // Revealing the auto-hidden menu temporarily changes visibleFrame on the desktop.
        return prefs.bool(forKey:"_HIHideMenuBar") || s.frame.maxY-s.visibleFrame.maxY<6
    }
    var below:Bool {prefs.bool(forKey:"floatV2")}
    var auto:Bool {prefs.bool(forKey:"hoverV5")}
    var outside:Any?,powerPending=false
    var contentHeight:CGFloat {data.page == .hub ? 254:210}
    var full:Bool {prefs.bool(forKey:"full")}
    var geometry:IslandGeometry {IslandGeometry(display?.frame.size ?? NSSize(width:1440,height:900))}
    var working:Bool {busy || powerPending || data.clock.deadline != nil || data.playing}
    var phaseLayer:CALayer?,lensBitmap:CGImage?,lensSize=NSSize.zero
    var compactSize:NSSize {
        if toast != nil {return NSSize(width:240,height:32)}
        if standalone || below {return working ? geometry.orb:geometry.idle}
        return NSSize(width:90,height:22)
    }
    var display:NSScreen? {NSScreen.screens.first(where:{$0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber == screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber}) ?? NSScreen.screens.first}
    func applicationDidFinishLaunching(_ n:Notification){
        testing=CommandLine.arguments.contains("--verify")
        if !testing,NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier ?? "local.qw.FlowIsland").count>1 {NSApp.terminate(nil);return}
        surface.configure(self)
        compactSurface.configure(self)
        if testing && !desktopTest && !CommandLine.arguments.contains("--motion-check") && ProcessInfo.processInfo.environment["FLOW_CAPTURE"]==nil {
            panel.alphaValue=0;panel.ignoresMouseEvents=true
        }
        if !testing {
            NotificationCenter.default.addObserver(self,selector:#selector(modeChanged),name:.NSProcessInfoPowerStateDidChange,object:nil)
        }
        data.changed={[weak self] in self?.refresh();self?.fitPage()};data.notice={[weak self] in self?.show($0)}
        if !testing {data.clock.restore()}
        warmLens()
        hub.refreshRunning()
        installAnchor()
        if !testing {tick();if prefs.bool(forKey:"dividerEnabled"){enableShelf(true)}}
        let nc=NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didWakeNotification,NSWorkspace.didActivateApplicationNotification] {
            nc.addObserver(self,selector:#selector(recheck),name:event,object:nil)
        }
        for event in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(self,selector:#selector(runningChanged),name:event,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(recheck),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        if let power=IOPSNotificationCreateRunLoopSource({ptr in
            if let ptr {Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue().powerChanged()}
        },Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue(){
            source=power;CFRunLoopAddSource(CFRunLoopGetMain(),power,.commonModes)
        }
        var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),pressed,1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
        let id=EventHotKeyID(signature:0x51464953,id:1)
        let rc=RegisterEventHotKey(UInt32(kVK_Space),UInt32(optionKey|controlKey|(testing ? shiftKey:0)),id,GetApplicationEventTarget(),0,&hotKey)
        layout(false);refresh()
        if testing && desktopTest {DesktopProbe(self).begin();return}
        if testing {if CommandLine.arguments.contains("--motion-check"){motionCheck()}else{verify()};return}
        radioStatus.start(self)
        shots.changed={ [weak self] in self?.view.needsDisplay=true }
        if !prefs.bool(forKey:"noShots") {shots.start()}
        // A menu bar preference change can settle after the screen notification.
        let watcher=Timer(timeInterval:3,repeats:true){ [weak self] _ in
            guard let self,self.lastStandalone != self.standalone else{return}
            self.layout(false);self.refresh()
        }
        watcher.tolerance=0.6;modeMonitor=watcher;RunLoop.main.add(watcher,forMode:.common)
        if CommandLine.arguments.contains("--preview") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45){ [self] in
                open();select(.hub)
                DispatchQueue.main.asyncAfter(deadline:.now()+7){ [weak self] in self?.close() }
            }
        } else if rc != noErr {show("⌃⌥ 空格 已被占用，请点菜单图标")}
        else if !prefs.bool(forKey:"seen") {prefs.set(true,forKey:"seen");show("Flow Island  ·  点击展开  ⌃⌥ 空格")}
    }
    func applicationWillTerminate(_ n:Notification){
        radioStatus.stop();shots.stop()
        divider?.length=15
        if let hotKey {UnregisterEventHotKey(hotKey)}
        if let handler {RemoveEventHandler(handler)}
        if let source {CFRunLoopSourceInvalidate(source)}
    }
    @objc func runningChanged(){
        hub.refreshRunning()
        if expanded && data.page == .hub {view.needsDisplay=true}
    }
    @objc func recheck(){
        if testing && !desktopTest {return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.24){[weak self] in
            guard let self else{return}
            if self.animation==nil || self.heldDisplay != nil && !self.heldPanel {
                if self.standalone != self.lastStandalone || self.display.map({self.target($0) != self.panel.frame}) == true {self.layout(false)}
            }
            self.tick();self.refresh()
        }
    }
    func target(_ s:NSScreen)->R{
        let size=expanded ? NSSize(width:404,height:contentHeight+(toast == nil ? 0:36)):compactSize
        let top=s.frame.maxY, gap=top-s.visibleFrame.maxY
        let margin=heldPanel ? heldInset : standalone ? max(s.safeAreaInsets.top+5,5):max(30,gap)+5
        let rect=anchorRect
        let mid=rect.width>0 && rect.intersects(s.frame) && !standalone && !below ? rect.midX : s.frame.midX
        let x=min(max(mid-size.width/2,s.frame.minX+8),s.frame.maxX-size.width-8)
        return R(x:round(x),y:top-margin-size.height,width:size.width,height:size.height)
    }
    func frame(_ r:R){
        if panel.frame != r {
            if panel.isVisible {panel.disableScreenUpdatesUntilFlush()}
            panel.setFrame(r,display:false,animate:false)
        }

        let radius=IslandGeometry.radius(r.size)
        glass.layer?.cornerRadius=radius
        view.frame=glass.bounds
        root.layoutSubtreeIfNeeded()
        view.needsDisplay=true
    }
    func separateCompact(_ b:R)->Bool {
        !expanded && (standalone || below) && (!testing || desktopTest) && b.height<74
    }
    // Both windows stay centered. The outgoing one retains its old dimensions
    // even after it is hidden. Only the incoming window receives the new frame.
    func present(_ next:IslandSurface,at b:R){
        let outgoing=panel
        surface=next
        frame(b)
        panel.displayIfNeeded()
        if !panel.isVisible {panel.orderFrontRegardless()}
        if outgoing !== panel {outgoing.orderOut(nil)}
    }
    func layout(_ animate:Bool=true){
        anchor.needsDisplay=true
        guard let s=display else{return}
        lastStandalone=standalone
        let b=target(s)
        if !hidden,animation != nil,motionGoal==b {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        let visible=root.layer?.mask?.presentation()?.bounds.size
        let prior=travel
        let liveSize=visible ?? motionStart ?? prior?.a
        let interrupted=animation != nil
        if interrupted {animation=nil}
        defer {if animation==nil && !expanded {releasePlacement()}}
        let dismiss = !standalone && !expanded && !below && toast == nil
        if hidden || (!standalone && !full && s.frame.maxY-s.visibleFrame.maxY<1 && !expanded) || (dismiss && (!animate || !panel.isVisible)) {
            finishMorph();panel.orderOut(nil);surface=expandedSurface;frame(b);return
        }
        let old=panel
        var a=old.frame
        if !old.isVisible && animate && expanded {
            a=R(x:b.midX-33,y:b.maxY-22,width:66,height:22)
        }
        if let liveSize,liveSize.width>1 {
            a=R(x:b.midX-liveSize.width/2,y:b.maxY-liveSize.height,width:liveSize.width,height:liveSize.height)
        }
        if (testing && !desktopTest) || (!old.isVisible && !expanded) || !animate || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || a==b {
            if interrupted {finishMorph()}
            if !expanded && old.isKeyWindow {old.resignKey()}
            if dismiss {old.orderOut(nil);surface=expandedSurface;frame(b)}
            else {present(separateCompact(b) ? compactSurface:expandedSurface,at:b)}
            return
        }
        if surface === compactSurface {
            view.down=nil;view.hover=nil
            expandedSurface.view.dragOver=view.dragOver;view.dragOver=false
            surface=expandedSurface
        }
        morph(a,b,dismiss,prior:prior)
        if !panel.isVisible {panel.displayIfNeeded();panel.orderFrontRegardless()}
        if old !== panel {old.orderOut(nil)}
    }
    func enter(){
        closeWork?.cancel()
        guard auto,!hidden,!expanded,animation==nil else{return}
        openWork?.cancel()
        let work=DispatchWorkItem{[weak self] in if let self,self.anchorRect.contains(NSEvent.mouseLocation) || (self.panel.isVisible && self.panel.frame.contains(NSEvent.mouseLocation)){self.open()}}
        openWork=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.26,execute:work)
    }
    func leave(){
        openWork?.cancel();closeWork?.cancel()
        guard auto,expanded,!pinned,!choosing else{return}
        let work=DispatchWorkItem{[weak self] in
            guard let self,!self.choosing,!self.pinned,!self.view.outgoing,!self.view.dragOver,!self.panel.frame.contains(NSEvent.mouseLocation),!self.anchorRect.contains(NSEvent.mouseLocation) else{return}
            self.close()
        }
        closeWork=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.55,execute:work)
    }
    func open(){
        closeWork?.cancel();openWork?.cancel();hidden=false
        if expanded {return}
        holdPlacement()
        if busy {data.page = .files}
        else if data.clock.active {data.page = .focus}
        else if data.playing {data.page = .audio}
        else if !data.files.isEmpty {data.page = .files}
        else {data.page = .hub}
        toastWork?.cancel();toast=nil;expanded=true;layout();refresh()
        if !testing {
            outside=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown]){[weak self] _ in
                self?.outsideClick()
            }
        }
    }
    func outsideClick(){
        guard expanded,!choosing,!pinned,!view.outgoing,!view.dragOver else{return}
        close()
    }
    func close(){
        if let outside {NSEvent.removeMonitor(outside);self.outside=nil}
        if !expanded {if hidden || animation==nil {layout(false)};return}
        toastWork?.cancel();toast=nil
        openWork?.cancel();closeWork?.cancel();pinned=false;expanded=false;quick.reset()
        view.down=nil;view.hover=nil;view.toolTip=nil
        // Return focus before the animation, never during the window resize.
        if panel.isKeyWindow {panel.resignKey()}
        layout();refresh()
    }
    func pin(){pinned.toggle();view.needsDisplay=true;if !pinned {leave()}}
    func toggle(){
        if expanded {close()} else {
            screen=NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)}
            open();panel.makeKey();panel.makeFirstResponder(view)
        }
    }
    func select(_ page:Page){quick.reset();let hadMessage=toast != nil;toast=nil;let old=data.page;data.page=page;view.hover=nil;view.transition(from:old,to:page);if expanded && (hadMessage || (old == .hub) != (page == .hub)) {layout(!testing)};refresh()}
    func show(_ msg:String){
        toastWork?.cancel();toast=msg;layout(!testing);view.needsDisplay=true
        let work=DispatchWorkItem{[weak self] in
            guard let self else{return};self.toast=nil;self.view.needsDisplay=true;self.layout(!self.testing)
        }
        toastWork=work;DispatchQueue.main.asyncAfter(deadline:.now()+2.3,execute:work)
    }
    func powerChanged(){
        let old=data.power,new=Power.read();data.power=new
        if old.plugged != new.plugged {show((new.plugged ? "已接入电源  ":"正在使用电池  ")+new.text)}
        else if new.level==20 && old.level>20 && !new.plugged {show("电量剩余 20%")}
        view.needsDisplay=true;anchor.needsDisplay=true
    }
    func fitPage(){
        guard let s=display,animation==nil else{return}
        if panel.frame.size != target(s).size {layout(!testing)}
    }
    func refresh(){
        ticker?.invalidate();ticker=nil;view.needsDisplay=true;anchor.needsDisplay=true
        let music=expanded && data.page == .audio && data.playing
        let timeVisible=expanded && data.page == .hub
        if data.clock.deadline != nil || music || timeVisible {
            let t=Timer(timeInterval:music ? 0.35:(data.clock.deadline == nil ? 60:1),repeats:true){[weak self] _ in self?.tick()}
            if !music && data.clock.deadline == nil {
                t.fireDate=Date(timeIntervalSince1970:floor(Date().timeIntervalSince1970/60)*60+60.03)
            }
            t.tolerance=0.08;ticker=t;RunLoop.main.add(t,forMode:.common)
        }
    }
    func tick(){
        if data.clock.deadline != nil && data.clock.left==0 {
            data.clock.reset();refresh();show("专注完成  ·  休息一下")
            if !testing && !prefs.bool(forKey:"quiet"){NSSound(named:"Glass")?.play()}
        }
        view.needsDisplay=true;anchor.needsDisplay=true
    }
    // Transport keys only on an explicit click. Do not read the user's media library.
    func mediaKey(_ code:Int) {
        guard [16,17,18].contains(code) else{return}
        guard CGPreflightPostEventAccess() else {
            show("控制媒体键需允许辅助功能")
            _=CGRequestPostEventAccess()
            return
        }
        for state in [0x0a,0x0b] {
            let flags=NSEvent.ModifierFlags(rawValue:UInt(state << 8))
            let ev=NSEvent.otherEvent(with:.systemDefined,location:.zero,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:0,context:nil,subtype:8,data1:(code << 16) | (state << 8),data2:-1)
            ev?.cgEvent?.post(tap:.cghidEventTap)
        }
    }
    func pick(_ music:Bool){
        choosing=true
        let dlg=NSOpenPanel();dlg.canChooseDirectories = !music;dlg.allowsMultipleSelection=true
        dlg.prompt=music ? "播放":"暂存"
        if music {dlg.allowedContentTypes=[.audio]}
        panel.orderOut(nil);NSApp.activate(ignoringOtherApps:true)
        if dlg.runModal() == .OK {
            if music {data.openTracks(dlg.urls)} else {data.add(dlg.urls)}
        }
        choosing=false;layout(false)
    }
    func reveal(_ f:URL){
        if FileManager.default.fileExists(atPath:f.path){NSWorkspace.shared.activateFileViewerSelecting([f]);if !pinned {close()}}
        else {show("原文件已移动或删除")}
    }
    var converter:URL? {
        guard let r=Bundle.main.resourceURL?.appendingPathComponent("worker_bin"),FileManager.default.isExecutableFile(atPath:r.path) else{return nil}
        return r
    }
    func convertMenu(){
        if busy {show("上一批文件仍在处理");return}
        let m=NSMenu()
        let ext=Set(data.files.map{$0.pathExtension.lowercased()})
        var items=[(String,String)]()
        if ext.contains("pdf"){items.append(("PDF → Word（提取文字）","pdf2docx"))}
        if !ext.isDisjoint(with:["docx","doc"]){items.append(("Word → PDF","docx2pdf"))}
        if !ext.isDisjoint(with:["png","jpg","jpeg","heic","tif","tiff","gif","webp","bmp","avif"]){
            items += [("图片 → PDF","img2pdf"),("图片 → JPG","jpg"),("图片 → PNG","png")]
        }
        if !ext.isDisjoint(with:["zip","tar","gz","tgz","bz2","xz"]){items.append(("解压到原目录","extract"))}
        items.append(("逐项打包 ZIP","zip"))
        for (title,action) in items {
            let i=m.addItem(withTitle:title,action:#selector(runTask(_:)),keyEquivalent:"")
            i.target=self;i.representedObject=action
        }
        choosing=true;m.popUp(positioning:nil,at:NSPoint(x:180,y:188),in:view);choosing=false;leave()
    }
    @objc func runTask(_ item:NSMenuItem){
        guard let key=item.representedObject as? String, let worker=converter else {show("未安装格式急救室组件");return}
        let urls=data.files
        guard !busy,!urls.isEmpty else{return}
        busy=true;show("正在处理 \(urls.count) 项…")
        DispatchQueue.global(qos:.userInitiated).async {
            let job=Process(),pipe=Pipe()
            job.executableURL=worker;job.arguments=["--json","--action",key,"--files"]+urls.map{$0.path}
            job.standardOutput=pipe;job.standardError=pipe
            var results=[URL](),reason=""
            do {
                try job.run()
                let output=pipe.fileHandleForReading.readDataToEndOfFile()
                job.waitUntilExit()
                for line in String(decoding:output,as:UTF8.self).split(separator:"\n"){
                    guard let o=try? JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any] else{continue}
                    if let s=o["output"] as? String {results.append(URL(fileURLWithPath:s))}
                    else if let s=o["message"] as? String,reason.isEmpty {reason=s}
                }
            }catch {reason=error.localizedDescription}
            let complete=results,err=reason
            DispatchQueue.main.async {
                self.busy=false
                if complete.isEmpty {self.show(err.isEmpty ? "未生成文件，请检查原件":String(err.prefix(17)))}
                else {
                    self.data.add(complete)
                    let suffix=key=="docx2pdf" || key=="pdf2docx" ? " · 请核对版式":" · 已暂存"
                    self.show("完成 \(complete.count)/\(urls.count) 项"+suffix)
                }
            }
        }
    }
    func options(_ e:NSEvent){
        let m=NSMenu();menuNeedsUpdate(m);choosing=true;NSMenu.popUpContextMenu(m,with:e,for:view);choosing=false;leave()
    }
    func menuNeedsUpdate(_ m:NSMenu){
        m.removeAllItems()
        func add(_ title:String,_ key:String,_ flag:Bool=false){
            let i=m.addItem(withTitle:title,action:#selector(option(_:)),keyEquivalent:"")
            i.target=self;i.representedObject=key;i.state=flag ? .on:.off
        }
        add(expanded ? "收起灵动岛    ⌃⌥ 空格":"展开灵动岛    ⌃⌥ 空格","toggle")
        add(hidden ? "显示灵动岛":"暂时隐藏","hide")
        m.addItem(.separator())
        add("自动暂存新截图","noShots",!prefs.bool(forKey:"noShots"))
        add("菜单栏隐藏时独立悬浮","disableSolo",solo)
        add("鼠标悬停展开","hoverV5",auto);add("额外显示居中悬浮岛","floatV2",below)
        add("启用菜单栏收纳线","divider",divider != nil)
        if divider != nil {add(folded ? "展开收纳的图标":"收起竖线左侧图标","fold")}
        add("整理系统菜单栏…","system")
        add("全屏时也显示","full",full);add("计时结束静音","quiet",prefs.bool(forKey:"quiet"))
        for (i,s) in NSScreen.screens.enumerated() where NSScreen.screens.count>1 {
            add(s.localizedName,"screen\(i)",s==display)
        }
        m.addItem(.separator());add("退出 Flow Island","quit")
    }
    @objc func option(_ item:NSMenuItem){
        guard let k=item.representedObject as? String else{return}
        switch k {
        case "toggle": toggle()
        case "noShots":
            let disable = !prefs.bool(forKey:k)
            prefs.set(disable,forKey:k)
            if disable {shots.stop()} else {shots.start()}
            view.needsDisplay=true
        case "divider":enableShelf(divider==nil)
        case "fold":foldShelf()
        case "system":settings("com.apple.ControlCenter-Settings.extension")
        case "hide":hidden.toggle();close()
        case "quit":if busy {show("转换结束后再退出")}else{NSApp.terminate(nil)}
        default:
            releasePlacement()
            if k.hasPrefix("screen"),let i=Int(k.dropFirst(6)),NSScreen.screens.indices.contains(i){screen=NSScreen.screens[i]}
            else {prefs.set(!prefs.bool(forKey:k),forKey:k)}
            layout(false)
        }
    }
}

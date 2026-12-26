import AppKit
import ImageIO
import Darwin

struct Shot {
    let file:URL
    let bytes:Data
    let preview:NSImage
    let created:Date
    static func candidate(_ url:URL,custom:String?=nil)->Bool {
        guard ["png","jpg","jpeg","heic","tif","tiff"].contains(url.pathExtension.lowercased()),
            let meta=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),
            meta.isRegularFile==true,meta.isSymbolicLink != true else{return false}
        if getxattr(url.path,"com.apple.metadata:kMDItemIsScreenCapture",nil,0,0,XATTR_NOFOLLOW)>0 {return true}
        let name=url.deletingPathExtension().lastPathComponent
        let prefixes=["截屏","螢幕快照","截圖","屏幕快照","Screenshot","Screen Shot","スクリーンショット","Bildschirmfoto","Capture d’écran"]+[custom].compactMap{$0}.filter{!$0.isEmpty}
        return prefixes.contains { name.hasPrefix($0) && (name.dropFirst($0.count).first?.isWhitespace == true || name.dropFirst($0.count).first?.isNumber == true) && name.range(of:"[0-9]{4}[-./年][0-9]{1,2}",options:.regularExpression) != nil }
    }
    static func load(_ url:URL)->Shot? {
        guard let attrs=try? url.resourceValues(forKeys:[.fileSizeKey,.creationDateKey,.isSymbolicLinkKey]),
              attrs.isSymbolicLink != true,let size=attrs.fileSize,size>0,size<=32*1024*1024,
              let bytes=try? Data(contentsOf:url),bytes.count==size,
              let src=CGImageSourceCreateWithData(bytes as CFData,nil),CGImageSourceGetStatus(src) == .statusComplete,
              let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
              let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,
              w>0,h>0,w<=32000,h<=32000,w*h<=60000000 else{return nil}
        let options=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:360] as CFDictionary
        guard let cg=CGImageSourceCreateThumbnailAtIndex(src,0,options) else{return nil}
        return Shot(file:url,bytes:bytes,preview:NSImage(cgImage:cg,size:.zero),created:attrs.creationDate ?? Date())
    }
}

final class ShotShelf {
    var changed:(()->Void)?
    var items=[Shot](),page=0,showImages=true
    var error:String?
    private(set) var connecting=false
    private var generation=UUID()
    private var source:DispatchSourceFileSystemObject?
    private let queue=DispatchQueue(label:"island.shots",qos:.utility)
    static var folder:URL {
        let defaults=UserDefaults.standard.persistentDomain(forName:"com.apple.screencapture")
        if let path=defaults?["location"] as? String,!path.isEmpty {
            return URL(fileURLWithPath:(path as NSString).expandingTildeInPath,isDirectory:true)
        }
        return FileManager.default.urls(for:.desktopDirectory,in:.userDomainMask)[0]
    }
    func stop(){connecting=false;generation=UUID();source?.cancel();source=nil;error=nil}
    func start(folder:URL=ShotShelf.folder){
        stop()
        let ticket=generation
        let since=Date()
        let custom=UserDefaults.standard.persistentDomain(forName:"com.apple.screencapture")?["name"] as? String
        connecting=true
        // Folder consent can block open(2) indefinitely. Never wait on AppKit.
        queue.async { [weak self] in
            let fd=Darwin.open(folder.path,O_EVTONLY | O_CLOEXEC)
            DispatchQueue.main.async {
                guard let self,self.generation==ticket else{if fd>=0 {Darwin.close(fd)};return}
                self.attach(fd,folder:folder,ticket:ticket,since:since,custom:custom)
            }
        }
    }
    private func attach(_ fd:Int32,folder:URL,ticket:UUID,since:Date,custom:String?){
        connecting=false
        defer{changed?()}
        guard fd>=0 else {error="无法读取截图目录，请检查文件夹权限";changed?();return}
        let watcher=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete],queue:queue)
        source=watcher
        watcher.setCancelHandler{Darwin.close(fd)}
        var seen=Set<String>()
        var pending:DispatchWorkItem?
        let workQueue=queue
        let scanDirectory:()->Void = { [weak self] in
            pending?.cancel()
            let scan=DispatchWorkItem{[weak self] in
                let keys:Set<URLResourceKey>=[.creationDateKey,.isRegularFileKey,.isSymbolicLinkKey]
                guard let files=try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles]) else{return}
                for file in files {
                    guard let birth=(try? file.resourceValues(forKeys:keys))?.creationDate,birth>=since,
                          Shot.candidate(file,custom:custom) else{continue}
                    let key=file.lastPathComponent+String(birth.timeIntervalSince1970)
                    guard seen.insert(key).inserted else{continue}
                    if seen.count>1024 {seen=Set(seen.suffix(512));seen.insert(key)}
                    self?.receive(file,ticket:ticket,tries:4)
                }
            }
            pending=scan;workQueue.asyncAfter(deadline:.now()+0.35,execute:scan)
        }
        watcher.setEventHandler(handler:scanDirectory)
        watcher.resume()
        queue.async {scanDirectory()}
    }
    private func receive(_ url:URL,ticket:UUID,tries:Int){
        guard let shot=Shot.load(url) else {
            if tries>0 {queue.asyncAfter(deadline:.now()+0.55){[weak self] in self?.receive(url,ticket:ticket,tries:tries-1)}}
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self,self.generation==ticket else{return}
            self.add(shot)
        }
    }
    func add(_ shot:Shot){
        items.removeAll{$0.file==shot.file}
        items.insert(shot,at:0);items.sort{$0.created>$1.created}
        while items.count>12 || items.reduce(0,{$0+$1.bytes.count})>80*1024*1024 {items.removeLast()}
        page=0;showImages=true;changed?()
    }
    func clear(){items=[];page=0;changed?()}
    func copy(_ item:Shot,to board:NSPasteboard)->Bool {
        guard let image=NSImage(data:item.bytes),image.isValid else{return false}
        board.clearContents()
        return board.writeObjects([image])
    }
}

extension IslandView {
    func drawNotes(){
        let d=data,shelf=owner.shots
        let images=shelf.showImages
        let nav=R(x:16,y:60,width:372,height:28)
        pill(nav,color(0xffffff,0.06))
        for i in 0...1 {
            let imageTab=i==0
            let count=imageTab ? shelf.items.count:d.clips.count
            let r=R(x:18+CGFloat(i)*186,y:62,width:182,height:24)
            if imageTab==images {pill(r,color(0xffffff,0.16))}
            let name=imageTab ? "截图":"文字"
            label(name+(count>0 ? "  "+String(count):""),r,12,.semibold,imageTab==images ? .white:soft)
            hit(r,name){[weak self] in shelf.showImages=imageTab;self?.dissolve();self?.needsDisplay=true}
        }
        if images {
            let disabled=owner.prefs.bool(forKey:"noShots")
            if shelf.items.isEmpty {
                let msg=shelf.error ?? (disabled ? "已暂停接收新截图":shelf.connecting ? "等待系统允许访问截图目录":"新截图会自动出现在这里")
                label(msg,R(x:22,y:100,width:360,height:25),14,.medium)
                label("仅保留在本机内存 · 最多 12 张",R(x:22,y:125,width:360,height:17),11,.medium,soft)
            }
            for (i,item) in shelf.items.dropFirst(shelf.page).prefix(3).enumerated(){
                let r=R(x:16+CGFloat(i)*126,y:96,width:120,height:54)
                NSGraphicsContext.saveGraphicsState()
                let shape=NSBezierPath(roundedRect:r,xRadius:10,yRadius:10)
                shape.addClip();color(0x000000,0.4).setFill();shape.fill()
                let sz=item.preview.size,k=min(r.width/sz.width,r.height/sz.height)
                let dst=R(x:r.midX-sz.width*k/2,y:r.midY-sz.height*k/2,width:sz.width*k,height:sz.height*k)
                item.preview.draw(in:dst,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                if hot(r) {pill(r,color(0x080909,0.52),10);glyph("doc.on.doc",r,15)}
                NSGraphicsContext.restoreGraphicsState()
                let file=FileManager.default.fileExists(atPath:item.file.path) ? item.file:nil
                hit(r,"复制截图 "+String(i+1),file){[weak self] in
                    guard let self else{return}
                    let copied=shelf.copy(item,to:.general)
                    self.owner.show(copied ? "已复制截图":"无法复制这张图")
                }
            }
            if shelf.items.count>3 {button(R(x:16,y:158,width:56,height:36),"下一组","arrow.right"){[weak self] in shelf.page=shelf.page+3>=shelf.items.count ? 0:shelf.page+3;self?.needsDisplay=true}}
            if !shelf.items.isEmpty {button(R(x:80,y:158,width:66,height:36),"清空"){shelf.clear()}}
            let title=disabled ? "开启截图暂存":shelf.error==nil ? "暂停截图暂存":"重新连接截图目录"
            button(R(x:154,y:158,width:234,height:36),title,"",disabled){[weak self] in
                guard let self else{return}
                let stop = !disabled && shelf.error==nil
                self.owner.prefs.set(stop,forKey:"noShots")
                if stop {shelf.stop()} else {shelf.start()}
                self.needsDisplay=true
            }
        } else {
            if d.clips.isEmpty {label("点按下方按钮后才读取文字",R(x:16,y:98,width:372,height:48),13,.medium,soft)}
            for (j,s) in d.clips.dropFirst(d.clipStart).prefix(2).enumerated(){
                let r=R(x:16,y:92+CGFloat(j)*30,width:372,height:29)
                if hot(r){pill(r,color(0xffffff,0.08),8)}
                label(String(s.prefix(70)).replacingOccurrences(of:"\n",with:" "),r.insetBy(dx:10,dy:0).divided(atDistance:310,from:.minXEdge).slice,13,.medium,.white,.left)
                glyph("doc.on.doc",R(x:349,y:r.minY,width:34,height:29),12,soft)
                hit(r,"复制文字"){[weak self] in let pb=NSPasteboard.general;pb.clearContents();pb.setString(s,forType:.string);self?.owner.show("已复制")}
            }
            if d.clips.count>2 {button(R(x:16,y:158,width:56,height:36),"下一页","arrow.right"){[weak self] in d.clipStart=d.clipStart+2>=d.clips.count ? 0:d.clipStart+2;self?.needsDisplay=true}}
            button(R(x:80,y:158,width:66,height:36),"清空"){[weak self] in d.clips=[];d.clipStart=0;self?.needsDisplay=true}
            button(R(x:154,y:158,width:234,height:36),"暂存剪贴板文字","",true){d.takeText()}
        }
    }
}

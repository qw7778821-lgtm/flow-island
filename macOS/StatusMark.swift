import AppKit
import CoreWLAN
import Network

enum RadioReading: Equatable {
    case unavailable, off, disconnected, linked(Int?), hotspot(Int?)
    static func measure(power:Bool, rssi:Int, rate:Double, routed:Bool, expensive:Bool=false)->Self {
        guard power else{return .off}
        let valid = (-100 ... -1).contains(rssi)
        guard routed || rate>0 || valid else{return .disconnected}
        let strength:Int? = valid ? (rssi >= -55 ? 4:rssi >= -67 ? 3:rssi >= -75 ? 2:1):nil
        // The monitor is scoped to Wi-Fi. Cost is a hint, not a device identifier.
        return routed && expensive ? .hotspot(strength):.linked(strength)
    }
    var description:String {
        switch self {
        case .unavailable:return "Wi-Fi 状态未知"
        case .off:return "Wi-Fi 已关闭"
        case .disconnected:return "Wi-Fi 未连接"
        case .hotspot:return "个人热点或计费 Wi-Fi"
        case .linked(let bars):return bars.map{"Wi-Fi 信号 \($0)/4"} ?? "Wi-Fi 已连接"
        }
    }
}

final class RadioStatus {
    private let queue=DispatchQueue(label:"island.wifi.status",qos:.utility)
    private let monitor=NWPathMonitor(requiredInterfaceType:.wifi)
    private var timer:DispatchSourceTimer?
    private weak var owner:Controller?
    var reading=RadioReading.unavailable
    func start(_ controller:Controller){
        owner=controller
        monitor.pathUpdateHandler={ [weak self] _ in self?.read() }
        monitor.start(queue:queue)
        let source=DispatchSource.makeTimerSource(queue:queue)
        source.schedule(deadline:.now()+6,repeating:6,leeway:.seconds(1))
        source.setEventHandler{[weak self] in self?.read()}
        timer=source;source.resume()
    }
    func stop(){timer?.cancel();monitor.cancel()}
    private func read(){
        let value:RadioReading
        let path=monitor.currentPath
        if let radio=CWWiFiClient.shared().interface(){
            value = .measure(power:radio.powerOn(),rssi:radio.rssiValue(),rate:radio.transmitRate(),routed:path.status == .satisfied,expensive:path.usesInterfaceType(.wifi) && path.isExpensive)
        } else {value = .unavailable}
        DispatchQueue.main.async{[weak self] in
            guard let self,self.reading != value else{return}
            self.reading=value
            self.owner?.view.needsDisplay=true
        }
    }
}

extension IslandView {
    func statusImage(_ size:NSSize)->CGImage? {
        guard let ctx=CGContext(data:nil,width:Int(size.width*2),height:Int(size.height*2),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        ctx.translateBy(x:0,y:size.height*2)
        ctx.scaleBy(x:2,y:-2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
        drawStatusMark(in:R(origin:.zero,size:size))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
    func drawStatusMark(){drawStatusMark(in:bounds)}
    private func drawStatusMark(in bounds:R){
        let radio=owner.radioStatus.reading,power=data.power
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.saveGState();defer{ctx.restoreGState()}
        ctx.translateBy(x:bounds.minX + (bounds.height*0.66).rounded(),y:bounds.midY)
        let scale=bounds.height/34
        ctx.scaleBy(x:scale,y:scale)
        let bright=color(0xf9fafc),dim=color(0x48494e)
        let active:NSColor
        if ProcessInfo.processInfo.isLowPowerModeEnabled {active=color(0xffd459)}
        else if power.charging {active=color(0x6aed9a)}
        else if power.level<=20 {active=color(0xff6961)}
        else {active=bright}
        func arc(_ cy:CGFloat,_ r:CGFloat,_ from:CGFloat,_ to:CGFloat,_ stroke:CGFloat,_ tint:NSColor){
            let path=NSBezierPath()
            path.appendArc(withCenter:NSPoint(x:0,y:cy),radius:r,startAngle:from,endAngle:to,clockwise:false)
            path.lineCapStyle = .round;path.lineWidth=stroke;tint.setStroke();path.stroke()
        }
        // One shared vertical axis. The gap below the arc is reserved for signal dots.
        if power.level>=0 {
            arc(3,11,-187,7,2.15,dim)
            let fraction=max(0.01,min(1,CGFloat(power.level)/100))
            arc(3,11,-187,-187+194*fraction,2.15,active)
        }
        var strength:Int?
        switch radio {
        case .hotspot(let bars):
            strength=bars
            glyph("personalhotspot",R(x:-7,y:-5.5,width:14,height:9),8,bright)
        case .linked, .disconnected:
            let connected:Bool
            if case .linked(let n)=radio {strength=n;connected=true}else{connected=false}
            let c=connected ? bright:dim
            arc(3,7.5,-132,-48,1.55,c)
            arc(3,4.6,-130,-50,1.55,c)
            pill(R(x:-1.25,y:0.5,width:2.5,height:2.5),c)
        case .off,.unavailable:
            glyph(radio == .off ? "wifi.slash":"questionmark",R(x:-8,y:-6,width:16,height:12),8,color(0xc0c1c5))
        }
        for i in 0..<4 {
            let x=(CGFloat(i)-1.5)*4
            pill(R(x:x-1.25,y:5.25,width:2.5,height:2.5),i<(strength ?? 0) ? bright:dim)
        }
    }
}

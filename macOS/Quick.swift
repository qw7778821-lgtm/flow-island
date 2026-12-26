import AudioToolbox
import AppKit
import CoreWLAN
import CoreAudio
import Carbon
import IOBluetooth

final class Quick {
    static let links=[("Wi-Fi","wifi","com.apple.wifi-settings-extension"),("蓝牙","antenna.radiowaves.left.and.right","com.apple.BluetoothSettings"),("声音","speaker.wave.2.fill","com.apple.Sound-Settings.extension"),("输入法与键盘","keyboard","com.apple.Keyboard-Settings.extension"),("菜单栏设置","menubar.rectangle","com.apple.ControlCenter-Settings.extension")]
    var index:Int?,generation=UUID(),title="",detail="",action="",second="",enabled=false
    var audio=Output(),sources=[TISInputSource](),selected=0
    let jobs=DispatchQueue(label:"island.radio",qos:.userInitiated)
    func reset(){
        index=nil;generation=UUID();title="正在读取…";detail="";action="";second="";enabled=false
    }
}

struct Output {
    var id=AudioDeviceID(0)
    init(){
        var address=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var count=UInt32(MemoryLayout<AudioDeviceID>.size)
        if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&count,&id) != 0 {id=0}
    }
    func property<T>(_ selector:AudioObjectPropertySelector,_ initial:T,_ set:Bool=false)->T? {
        guard id != 0 else{return nil}
        var address=AudioObjectPropertyAddress(mSelector:selector,mScope:kAudioDevicePropertyScopeOutput,mElement:0)
        var value=initial,size=UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to:&value){ ptr in
            let result=set ? AudioObjectSetPropertyData(id,&address,0,nil,size,ptr):AudioObjectGetPropertyData(id,&address,0,nil,&size,ptr)
            return result==noErr ? ptr.pointee:nil
        }
    }
    var level:Float? {property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,Float(0)) ?? property(kAudioDevicePropertyVolumeScalar,Float(0))}
    var mute:UInt32? {property(kAudioDevicePropertyMute,UInt32(0))}
    func adjust(_ delta:Float)->Bool {
        guard let old=level else{return false}
        let value=min(1,max(0,old+delta))
        return property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,value,true) != nil || property(kAudioDevicePropertyVolumeScalar,value,true) != nil
    }
}
func sourceText(_ source:TISInputSource,_ key:CFString)->String {
    guard let ptr=TISGetInputSourceProperty(source,key) else{return ""}
    return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
}
extension Controller {
    func submenu(_ index:Int?,wifiPower:Bool?=nil,devices:Bool=false){
        let q=quick
        if q.index != index {view.dissolve()}
        q.reset();q.index=index;view.hover=nil;view.needsDisplay=true;view.down=nil
        guard let index else{return}
        let token=q.generation
        switch index {
        case 0:
            q.jobs.async {
                let radio=CWWiFiClient.shared().interface()
                var failed=false
                if let wifiPower,let radio {do {try radio.setPower(wifiPower)}catch{failed=true}}
                let on=radio?.powerOn() == true
                let strength=radio?.rssiValue() ?? 0
                let linked=on && ((radio?.transmitRate() ?? 0)>0 || strength<0)
                let name=linked ? radio?.ssid():nil
                let available=radio != nil
                DispatchQueue.main.async {
                    guard token==q.generation else{return}
                    q.title = !available ? "未找到无线接口":on ? (linked ? name ?? "Wi-Fi 已连接":"Wi-Fi 已开启"):"Wi-Fi 已关闭"
                    q.detail=failed ? "系统未允许切换，请使用完整设置":linked && strength<0 ? "信号强度  \(strength) dBm":on ? "可在完整设置中选择网络":"无线网络未开启"
                    q.action=available ? (on ? "关闭 Wi-Fi":"开启 Wi-Fi"):""
                    q.enabled=on
                    self.view.needsDisplay=true
                }
            }
        case 1:
            q.title="蓝牙设备";q.detail="查看已配对设备的连接状态";q.action="查看设备"
            if devices {
                q.action="";q.detail="正在读取设备…"
                q.jobs.async {
                    let all=IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
                    let names=all.filter{$0.isConnected()}.compactMap{$0.name}
                    let count=all.count
                    DispatchQueue.main.async {
                        guard token==q.generation else{return}
                        q.title=count==0 ? "未读取到配对设备":"已连接 \(names.count) 台 · 已配对 \(count) 台"
                        q.detail=names.isEmpty ? "无连接或未授权访问":names.joined(separator:"、")
                        q.action="刷新";self.view.needsDisplay=true
                    }
                }
            }
        case 2:
            q.audio=Output()
            q.title=q.audio.level.map{"输出音量  \(Int(($0*100).rounded()))%"} ?? "此输出不支持调节音量"
            q.detail=q.audio.mute==1 ? "已静音":"当前声音输出"
            if let mute=q.audio.mute {q.action=mute==1 ? "取消静音":"静音"}
        case 3:
            let filter=[kTISPropertyInputSourceIsSelectCapable as String:true,kTISPropertyInputSourceIsEnabled as String:true] as CFDictionary
            q.sources=(TISCreateInputSourceList(filter,false).takeRetainedValue() as? [TISInputSource] ?? []).filter{sourceText($0,kTISPropertyInputSourceCategory)==kTISCategoryKeyboardInputSource as String}
            let current=TISCopyCurrentKeyboardInputSource().takeRetainedValue()
            let id=sourceText(current,kTISPropertyInputSourceID)
            q.selected=q.sources.firstIndex{sourceText($0,kTISPropertyInputSourceID)==id} ?? 0
            q.title=sourceText(current,kTISPropertyLocalizedName)
            q.detail="当前输入法"
            if q.sources.count>1 {q.action="切换到 "+sourceText(q.sources[(q.selected+1)%q.sources.count],kTISPropertyLocalizedName)}
        default:
            q.title="灵动岛偏好";q.detail=auto ? "指针停留时自动展开":"点击或快捷键展开"
            q.action=auto ? "关闭悬停":"开启悬停";q.second=prefs.bool(forKey:"quiet") ? "开启提示音":"计时静音"
        }
    }
    func quickAction(_ index:Int,_ step:Int=0){
        let q=quick
        guard q.index==index else{return}
        switch index {
        case 0:submenu(0,wifiPower:!q.enabled);return
        case 1:submenu(1,devices:true);return
        case 2:
            guard q.audio.id==Output().id else{submenu(2);return}
            let ok=step==0 ? q.audio.property(kAudioDevicePropertyMute,UInt32(q.audio.mute==1 ? 0:1),true) != nil:q.audio.adjust(Float(step)*0.0625)
            if !ok {q.detail="当前设备不允许此操作";view.needsDisplay=true;return}
        case 3:
            guard q.sources.count>1 else{return}
            if TISSelectInputSource(q.sources[(q.selected+1)%q.sources.count]) != noErr {q.detail="系统未允许切换";view.needsDisplay=true;return}
        default:
            let key=step==0 ? "hoverV5":"quiet";prefs.set(!prefs.bool(forKey:key),forKey:key)
        }
        submenu(index)
    }
}
extension IslandView {
    func drawQuick(_ i:Int){
        let q=owner.quick,link=Quick.links[i]
        let back=R(x:20,y:58,width:34,height:32)
        button(back,"返回常用","chevron.left"){[weak self] in self?.owner.submenu(nil)}
        label(link.0,R(x:66,y:58,width:272,height:32),14,.semibold)
        let mark=R(x:32,y:108,width:49,height:49)
        pill(mark,color(0x86c7ff,0.18));glyph(link.1,mark,20,color(0xbceaff))
        label(q.title,R(x:96,y:103,width:284,height:29),18,.semibold,.white,.left)
        label(q.detail,R(x:96,y:133,width:284,height:24),12,.medium,color(0xd5d8e4),.left)
        if !q.action.isEmpty {
            button(R(x:24,y:171,width:i==2 || i==4 ? 172:356,height:35),q.action,"",true){[weak self] in self?.owner.quickAction(i)}
        }
        if i==2 && q.audio.level != nil {
            for step in [-1,1] {button(R(x:step<0 ? 208:298,y:171,width:82,height:35),step<0 ? "减小音量":"增大音量",step<0 ? "minus":"plus"){[weak self] in self?.owner.quickAction(i,step)}}
        } else if i==4 {
            button(R(x:208,y:171,width:172,height:35),q.second){[weak self] in self?.owner.quickAction(i,1)}
        }
        let more=R(x:95,y:211,width:214,height:33)
        label("打开系统设置  ↗",more,12,.medium,hot(more) ? .white:color(0xcad4ef))
        hit(more,"打开系统设置"){[weak self] in self?.owner.settings(link.2)}
    }
}

import AppKit

extension Controller {
    @objc func modeChanged(){
        DispatchQueue.main.async { [weak self] in self?.view.needsDisplay=true;self?.anchor.needsDisplay=true }
    }
    func changePower(){
        guard !testing,!powerPending else{return}
        let source=Power.read()
        guard source.level>=0 else{show("未能读取供电状态");return}
        let on = !ProcessInfo.processInfo.isLowPowerModeEnabled
        let scope=source.plugged ? "-c":"-b"
        // Only the current power profile. No saved credential or privileged helper.
        let command="/usr/bin/pmset "+scope+" lowpowermode "+(on ? "1":"0")
        let task=Process()
        task.executableURL=URL(fileURLWithPath:"/usr/bin/osascript")
        task.arguments=["-e","do shell script \""+command+"\" with administrator privileges"]
        task.standardOutput=FileHandle.nullDevice;task.standardError=FileHandle.nullDevice
        powerPending=true;choosing=true;view.needsDisplay=true
        task.terminationHandler={ [weak self] job in
            DispatchQueue.main.asyncAfter(deadline:.now()+0.65){
                guard let self else{return}
                self.choosing=false;self.powerPending=false
                let changed=ProcessInfo.processInfo.isLowPowerModeEnabled==on
                self.show(job.terminationStatus != 0 ? "已取消或未获授权，可在电池设置中调整":changed ? (on ? "省电模式已开启":"省电模式已关闭"):"系统尚未确认，打开电池设置核对")
            }
        }
        do {try task.run()} catch {powerPending=false;choosing=false;show("请在电池设置中切换")}
    }
}
extension IslandView {
    func powerButton(_ r:R,_ compact:Bool){
        let on=ProcessInfo.processInfo.isLowPowerModeEnabled
        let title=owner.powerPending ? "等待授权":on ? "关闭省电模式":"开启省电模式"
        let yellow=color(0xffd859)
        if on || hot(r) || !compact {pill(r,on ? yellow:color(0xffffff,hot(r) ? 0.19:0.10))}
        if compact {glyph(owner.powerPending ? "ellipsis":"leaf.fill",r,15,on ? ink:color(0xe1e5ec))}
        else {label(title,r,13,.semibold,on ? ink:.white)}
        hit(r,title){[weak self] in self?.owner.changePower()}
    }
}


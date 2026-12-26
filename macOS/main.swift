import AppKit
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--icon" {icon(CommandLine.arguments[2]);exit(0)}
let controller=Controller()
app.delegate=controller
app.run()

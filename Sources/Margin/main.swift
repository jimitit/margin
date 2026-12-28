import Cocoa
class Prototype:NSObject {
    @objc func rewrite(_ b:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>){
        serviceEdit(b){$0+"!"}
    }
}
let app = NSApplication.shared
let provider = Prototype()
app.servicesProvider = provider
let panel = Palette()
panel.place(NSSize(width:320,height:80),at:NSEvent.mouseLocation)
panel.contentView = NSTextField(labelWithString: AXIsProcessTrusted() ? "Ready" : "Use Services")
panel.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline:.now()+0.25){app.terminate(nil)}
app.run()

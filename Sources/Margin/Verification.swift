import SwiftUI

extension Controller {
    @MainActor func exercise() async {
        let dir=URL(fileURLWithPath:args.last!,isDirectory:true)
        func pause(_ ms:UInt64=100) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func shot(_ name:String) async {
            await pause()
            let v=panel.contentView!
            fputs("capture \(name) \(v.bounds)\n",stderr)
            v.layoutSubtreeIfNeeded()
            let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name+".png"))
        }
        func press(_ code:UInt16,_ char:String=""){
            let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,context:nil,characters:char,charactersIgnoringModifiers:char,isARepeat:false,keyCode:code)!
            NSApp.sendEvent(e)
        }
        anchor=NSPoint(x:NSScreen.main!.visibleFrame.midX-165,y:NSScreen.main!.visibleFrame.midY+180)
        panel.appearance=NSAppearance(named:.aqua)
        show(.welcome)
        await shot("01-first-launch")
        setup()
        await shot("02-keychain")
        draft="dummy"
        save()
        for i in 0...4 {shortcut=i}
        shortcut=0
        router=true
        for value in Edit.models {model=value}
        router=false;model=Edit.models[0]
        floating=true
        block+=",demo"
        await pause(350);await shot("03-settings")
        floating=false
        show(.denied)
        await shot("04-accessibility-denied")
        access()
        begin(" ")
        await shot("05-empty")
        clipboard()
        service=true
        show(.choose)
        await shot("06-bar-light")
        panel.appearance=NSAppearance(named:.darkAqua)
        await shot("07-bar-dark")
        panel.appearance=NSAppearance(named:.aqua)
        service=true
        for i in 0...4 {
            begin(sample)
            if i==4 {press(48);await pause();precondition(typing);instruction="make firmer";start(i)}
            else {press(UInt16(18+i),String(i+1))}
            precondition(page == .waiting)
            start(2)
            if i==1 {await shot("08-waiting")}
            await pause(350)
            if i==0 {precondition(returned?.contains("the files")==true);returned=nil;continue}
            precondition(page == .preview)
            await shot("09-diff-\(i)")
            if i==1 {
                panel.appearance=NSAppearance(named:.darkAqua)
                await shot("10-diff-dark")
                panel.appearance=NSAppearance(named:.aqua)
                press(48)
                precondition(page == .choose)
                start(i);await pause(350)
            }
            press(36)
            precondition(returned != nil)
            returned=nil
        }
        service=false
        close()
        let board=NSPasteboard.withUniqueName()
        board.setString(sample,forType:.string)
        let call=Timer.scheduledTimer(withTimeInterval:0.08,repeats:false){_ in
            var failure:NSString?
            self.rewrite(board,userData:nil,error:&failure)
        }
        _=Timer.scheduledTimer(withTimeInterval:0.3,repeats:false){_ in
            if self.page == .choose {self.start(0)}
        }
        _=Timer.scheduledTimer(withTimeInterval:2,repeats:false){_ in
            if self.service && self.preset==0 {self.close()}
        }
        await pause(800)
        precondition(!call.isValid && board.string(forType:.string)?.contains("the files")==true)
        board.releaseGlobally()
        clipboard()
        start(1)
        press(53)
        await pause(350)
        precondition(!panel.isVisible)
        clipboard()
        start(0);await pause(350)
        precondition(page == .copy)
        await shot("11-copy")
        apply()
        begin("નમસ્તે @Mira 👋 `code` https://example.org")
        start(0);await pause(350)
        precondition(page == .unchanged)
        await shot("12-unchanged")
        begin(String(repeating:"a",count:10000))
        precondition(page == .choose)
        begin(sample)
        for p in Problem.allCases where p != .empty {
            problem=p;show(.failure)
            await shot("13-\(String(describing:p))")
        }
        close()
        status.button?.performClick(nil)
        precondition(page == .settings)
        toggle()
        precondition(!panel.isVisible)
        print("UI checks passed")
        fflush(stdout)
        for _ in 0..<240 {
            if FileManager.default.fileExists(atPath:dir.appendingPathComponent("exit").path){break}
            await pause()
        }
        quit()
    }
}

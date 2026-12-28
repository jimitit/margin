import Cocoa
let app = NSApplication.shared
func render(_ width:Int,_ height:Int,_ path:String,_ draw:()->Void){
 let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
 draw()
 NSGraphicsContext.restoreGraphicsState()
 try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ color:NSColor){
 color.setFill()
 NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
}
let ink=NSColor(red:0.05,green:0.29,blue:0.26,alpha:1)
func mark(_ i:Int){
 box(9,9,82,82,18,[ink,.systemOrange,.black][i])
 if i==0 {
    for (y,w) in [(64,48),(48,32),(32,44)] {box(26,CGFloat(y),CGFloat(w),7,3.5,y==32 ? .systemMint:.white)}
    NSGraphicsContext.current!.cgContext.translateBy(x:60,y:46)
    NSGraphicsContext.current!.cgContext.rotate(by:0.78)
    box(0,0,20,7,3.5,.white)
 } else if i==1 {box(25,24,10,52,3,.black);box(42,40,32,10,3,.black)}
 else {box(24,24,52,52,26,.systemYellow);box(38,38,24,24,12,.black)}
}
render(1110,490,"Artwork/Studies.png"){
 box(0,0,1110,490,0,.init(white:0.87,alpha:1))
 for i in 0...2 {
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current!.cgContext.translateBy(x:CGFloat(i*370),y:0)
 let bg:[NSColor]=[.white,.init(red:1,green:0.96,blue:0.84,alpha:1),.black]
 let fg:NSColor=i==2 ? .white:.black
 let tint:NSColor=[ink,.systemBrown,.systemYellow][i]
 func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor?=nil){
 let font:NSFont=[.systemFont(ofSize:size,weight:.medium),.init(name:"Georgia",size:size)!, .monospacedSystemFont(ofSize:size,weight:.regular)][i]
 (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:font,.foregroundColor:color ?? fg])
 }
 let radius:CGFloat=[15,1,26][i]
 func plate(_ y:CGFloat,_ h:CGFloat){box(16,y,338,h,radius,bg[i]); if i==1{box(22,y,3,h,0,.systemOrange)}}
 plate(356,112)
 label(["Margin","Proof sheet","COMMAND"][i],36,429,18,tint)
 label(["1   Grammar          2   Clean & crisp","Correct    /    Clarify    /    Shorten","[1] FIX  [2] CUT  [3] WARM"][i],36,400,15)
 label("Ask for an edit…",36,370,14,.systemGray)
 plate(218,119)
 label(["Clean & crisp","Revision","-24%"][i],36,302,14,tint)
 label(["Can we  please  ship today?","Before     Can we please ship?","− Please let me know"][i],36,268,18)
 if i==0{box(106,278,56,1,0,.systemRed)}
 label(["Tab   Change                  ↵   Replace","After        Can we ship?","+ Let me know     ↵ APPLY"][i],36,234,15,tint)
 plate(24,174)
 label(["Margin","Preferences","CONFIG"][i],36,155,19,tint)
 label(["Shortcut                       ⇧⌘R","1. Keyboard     ⇧⌘R","KEYS       CMD SHIFT R"][i],36,113,15)
 label(["Selection button           Off","2. Selection      Off","BUBBLE     OFF"][i],36,80,15)
 label("Quit",36,43,14)
 NSGraphicsContext.current!.cgContext.translateBy(x:247,y:100)
 mark(i)
 NSGraphicsContext.restoreGraphicsState()
 }
}
for n in [16,32,128,256,512] {
 for scale in [1,2]{
 let d=n*scale
 render(d,d,".proof/Margin.iconset/icon_\(n)x\(n)\(scale==2 ? "@2x":"").png"){
 NSGraphicsContext.current!.cgContext.scaleBy(x:CGFloat(d)/100,y:CGFloat(d)/100)
 mark(0)
 }
 }
}

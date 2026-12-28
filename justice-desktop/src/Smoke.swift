import AppKit
import WebKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
class Check:NSObject,WKNavigationDelegate {
    func webView(_ view:WKWebView,didFinish navigation:WKNavigation!) {
        let code = """
        (()=>{
          const headings=[]
          for(let i=0;i<11;i++){go(i);headings.push(document.querySelector('h1').textContent)}
          go(10);if(!document.getElementById("robust").textContent.includes("sensitivity"))throw Error("Missing weight sensitivity")
          go(7);document.getElementById('sample').click()
          const shadow=document.getElementById('atlasFrame').shadowRoot
          if(!shadow.getElementById('register').innerText.includes('16:05')||!shadow.getElementById('terrain').childElementCount) throw Error('Evidence comparison failed')
          go(8);scanDemo()
          if(!document.getElementById('measurement').textContent.includes('Contour'))throw Error('Scanner analysis failed')
          scene=1;go(0);if(document.querySelectorAll('#events circle').length!==1083)throw Error('Annual distribution failed')
          scene=2;go(0);if(!document.getElementById('studyBody').textContent.includes('5,782'))throw Error('Call counts failed')
          scene=0
          go(4); document.getElementById('label').value='Smoke sample'; saveCSV()
          if(!document.querySelector('#curve svg'))throw Error('Missing forecast')
          go(6)
          if(!document.querySelector('#outSeries'))throw Error('Missing sharing selector')
          go(0)
          if(!document.querySelector('#map svg'))throw Error('Missing atlas')
          return headings.join(' / ')
        })()
        """
        view.evaluateJavaScript(code){ result,error in
            if let problem=error { print("WebKit error",problem); exit(1) }
            print("WebKit UI passed",result ?? "")
            view.takeSnapshot(with:nil){ image, error in
                if let data=image?.tiffRepresentation, let bitmap=NSBitmapImageRep(data:data),let png=bitmap.representation(using:.png,properties:[:]) {
                    try? png.write(to:URL(fileURLWithPath:"out/City-Atlas.png"))
                }
                exit(0)
            }
        }
    }
}
let check=Check()
let config=WKWebViewConfiguration()
config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(x:0,y:0,width:1280,height:900),configuration:config)
let win=NSWindow(contentRect:view.frame,styleMask:[.titled],backing:.buffered,defer:false)
win.contentView=view
win.orderFrontRegardless()
view.navigationDelegate=check
let url=URL(fileURLWithPath:CommandLine.arguments[1])
view.loadFileURL(url,allowingReadAccessTo:url.deletingLastPathComponent())
DispatchQueue.main.asyncAfter(deadline:.now()+45){print("WebKit load timed out");exit(1)}
app.run()

import AppKit
import WebKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
class Check:NSObject,WKNavigationDelegate {
    func webView(_ view:WKWebView,didFinish navigation:WKNavigation!) {
        let code = """
        (()=>{
          const headings=[]
          for(let i=0;i<7;i++){go(i);headings.push(document.querySelector('h1').textContent)}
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
            print("WebKit UI passed",result ?? "");exit(0)
        }
    }
}
let check=Check()
let config=WKWebViewConfiguration()
config.websiteDataStore = .nonPersistent()
let view=WKWebView(frame:NSRect(x:0,y:0,width:1280,height:900),configuration:config)
view.navigationDelegate=check
let url=URL(fileURLWithPath:CommandLine.arguments[1])
view.loadFileURL(url,allowingReadAccessTo:url.deletingLastPathComponent())
DispatchQueue.main.asyncAfter(deadline:.now()+45){print("WebKit load timed out");exit(1)}
app.run()

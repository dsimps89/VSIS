import AppKit
import LocalAuthentication
import WebKit

import AVFoundation
import CoreImage
final class OpticalCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session=AVCaptureSession()
    private let queue=DispatchQueue(label:"VSIS.Camera")
    private let engine=CIContext(options:nil)
    private var last=Double.zero
    var handler:((String?)->Void)?
    func start(){
        queue.async {
            let output=AVCaptureVideoDataOutput()
            guard let device=AVCaptureDevice.default(for:.video),let input=try? AVCaptureDeviceInput(device:device),self.session.canAddInput(input) else {self.emit(nil);return}
            if self.session.canSetSessionPreset(.vga640x480){self.session.sessionPreset = .vga640x480}
            self.session.addInput(input)
            guard self.session.canAddOutput(output) else {self.emit(nil);return}
            output.alwaysDiscardsLateVideoFrames=true
            output.setSampleBufferDelegate(self,queue:self.queue)
            self.session.addOutput(output)
            self.session.startRunning()
        }
    }
    func stop(){ queue.async {self.session.stopRunning()} }
    func emit(_ s:String?){DispatchQueue.main.async {self.handler?(s)}}
    func captureOutput(_ output:AVCaptureOutput,didOutput buffer:CMSampleBuffer,from connection:AVCaptureConnection){
        let t=ProcessInfo.processInfo.systemUptime
        guard t-last>0.11, let pb=CMSampleBufferGetImageBuffer(buffer) else {return}
        last=t
        let raw=CIImage(cvPixelBuffer:pb).oriented(.upMirrored)
        let image=raw.transformed(by:CGAffineTransform(scaleX:320/raw.extent.width,y:240/raw.extent.height))
        if let bytes=engine.jpegRepresentation(of:image,colorSpace:CGColorSpaceCreateDeviceRGB(),options:[:]){
            emit(bytes.base64EncodedString())
        }
    }
}

final class Workspace: NSObject, NSApplicationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate, WKNavigationDelegate {
    private var optical:OpticalCapture?
    private var cameraRequest=0
    func stopCamera(){
        cameraRequest += 1
        optical?.stop()
        optical=nil
    }
    func beginCamera(){
        stopCamera()
        let id=cameraRequest
        AVCaptureDevice.requestAccess(for:.video){allowed in
            DispatchQueue.main.async {
                guard self.cameraRequest==id else {return}
                guard allowed else { self.web.evaluateJavaScript("nativeError('Camera permission denied. Choose a photo or enable Camera for VSIS in System Settings.')");return }
                let capture=OpticalCapture()
                self.optical=capture
                capture.handler={ [weak self] image in
                    guard let owner=self,owner.cameraRequest==id else {return}
                    if let image=image {
                        owner.web.callAsyncJavaScript("return nativeImage(frame)",arguments:["frame":image],in:nil,in:.page,completionHandler:nil)
                    }else{
                        owner.web.evaluateJavaScript("nativeError('Camera unavailable. Try photo mode.')")
                    }
                }
                capture.start()
            }
        }
    }

    var folder: URL?
    let folderQueue = DispatchQueue(label: "VSIS.folder")
    func notify(_ value: [String:Any]) {
        web.callAsyncJavaScript("window.onShare(result)", arguments:["result":value], in:nil, in:.page, completionHandler:nil)
    }
    func exchange(_ message: WKScriptMessage) {
        guard let dict = message.body as? [String:Any], let action = dict["action"] as? String,
          let text = dict["payload"] as? String, text.utf8.count <= 5000000 else {return}
        switch action {
        case "cameraOn":beginCamera()
        case "cameraOff":stopCamera()
        case "evidence":
            guard let file=try? JSONDecoder().decode([String:String].self,from:Data(text.utf8)),let body=file["body"],let name=file["name"] else {return}
            let ext=URL(fileURLWithPath:name).pathExtension
            guard ["json","txt","csv"].contains(ext) else {return}
            let panel=NSSavePanel()
            panel.nameFieldStringValue="VSIS-evidence."+ext
            if panel.runModal() == .OK,let file=panel.url {
                do {try body.write(to:file,atomically:true,encoding:.utf8)} catch {NSAlert(error:error).runModal()}
            }
        case "choose":
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "Connect"
            panel.message = "Choose a dedicated VSIS folder on a trusted network drive."
            if panel.runModal() == .OK, let url = panel.url {
                folder = url
                notify(["name":url.lastPathComponent])
            }
        case "leave": folder = nil
        case "export":
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "VSIS-counts.csv"
            if panel.runModal() == .OK, let url = panel.url {
                do {try text.write(to:url,atomically:true,encoding:.utf8)}
                catch {NSAlert(error:error).runModal()}
            }
        case "write","read":
            guard let url=folder else {notify(["error":"Choose a shared folder."]);return}
            folderQueue.async {
                var result:[String:Any]
                do {
                    if action == "read" {
                        let files = try FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey],options:[.skipsHiddenFiles])
                        let dataFiles=files.filter { $0.lastPathComponent.range(of:"^vsis-[0-9a-f-]{36}[.]json$", options:.regularExpression) != nil }
                        var contents=[String]()
                        if dataFiles.count > 100 {
                            result=["error":"More than 100 snapshots. Archive older files or select another folder."]
                        } else {
                            for file in dataFiles {
                                let info=try file.resourceValues(forKeys:[.isSymbolicLinkKey,.isRegularFileKey,.fileSizeKey])
                                guard info.isSymbolicLink != true, info.isRegularFile == true, (info.fileSize ?? Int.max) <= 10000 else {continue}
                                let handle=try FileHandle(forReadingFrom:file)
                                defer {try? handle.close()}
                                if let bytes=try handle.read(upToCount:10001),bytes.count<=10000,let str=String(data:bytes,encoding:.utf8){contents.append(str)}
                            }
                            result=["items":contents]
                        }
                    } else {
                        let data=Data(text.utf8)
                        guard data.count<=10000, let d=try JSONSerialization.jsonObject(with:data) as? [String:Any],Set(d.keys)==Set(["name","id","time","version","csv"]),let csv=d["csv"] as? String,csv.range(of:"^period,count(\\n[0-9]{4}(-[0-9]{2})?,[0-9]{1,8}){2,120}$",options:.regularExpression) != nil else { throw CocoaError(.fileWriteUnknown) }
                        let path=url.appendingPathComponent("vsis-"+UUID().uuidString.lowercased()+".json")
                        try data.write(to:path,options:.atomic)
                        result=["saved":true]
                    }
                } catch {result=["error":error.localizedDescription]}
                let reply=result
                DispatchQueue.main.async {if self.folder == url {self.notify(reply)}}
            }
        default: break
        }
    }

    var window: NSWindow!
    var web: WKWebView!
    var auth = LAContext()
    var downloads = Set<WKDownload>()
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        let menu = NSMenu()
        let item = NSMenuItem()
        menu.addItem(item)
        let file = NSMenu()
        file.addItem(withTitle:"Lock workspace",action:#selector(lock),keyEquivalent:"l").target = self
        file.addItem(withTitle:"Quit VSIS",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.submenu = file
        let edit = NSMenuItem()
        menu.addItem(edit)
        let m = NSMenu(title:"Edit")
        for (label, key) in [("Cut","x"),("Copy","c"),("Paste","v"),("Select All","a")] {
            m.addItem(withTitle:label,action:NSSelectorFromString(label == "Select All" ? "selectAll:" : label.lowercased()+":"),keyEquivalent:key)
        }
        edit.submenu = m
        NSApp.mainMenu = menu
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:1180,height:780),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title = "VSIS • Justice Atlas"
        window.center()
        window.isReleasedWhenClosed = false
        unlock()
    }
    @objc func lock() { stopCamera(); web.evaluateJavaScript("if(page===8)clearScan()"); window.orderOut(nil); unlock() }
    func unlock() {
        auth = LAContext()
        auth.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Open the VSIS aggregate workspace") { ok,_ in
            DispatchQueue.main.async {
                guard ok else { NSApp.terminate(nil);return }
                if self.web == nil {
                    let c = WKWebViewConfiguration()
                    c.userContentController.add(self,name:"print")
                    c.userContentController.add(self,name:"exchange")
                    self.web = WKWebView(frame:self.window.contentView!.bounds,configuration:c)
                    self.web.uiDelegate = self
                    self.web.navigationDelegate = self
                    self.window.contentView = self.web
                    let file = Bundle.main.url(forResource:"VSIS",withExtension:"html")!
                    self.web.loadFileURL(file,allowingReadAccessTo:file.deletingLastPathComponent())
                }
                self.window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps:true)
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func webView(_ webView: WKWebView,runOpenPanelWith parameters:WKOpenPanelParameters,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping ([URL]?)->Void) {
        let p=NSOpenPanel()
        p.allowsMultipleSelection=parameters.allowsMultipleSelection
        completionHandler(p.runModal() == .OK ? p.urls : nil)
    }
    func webView(_ webView:WKWebView,runJavaScriptConfirmPanelWithMessage message:String,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping (Bool)->Void){
        let a=NSAlert()
        a.messageText=message
        a.addButton(withTitle:"Confirm")
        a.addButton(withTitle:"Cancel")
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage){
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.isFileURL == true else {return}
        if message.name == "exchange" {exchange(message)} else { web.printOperation(with:NSPrintInfo.shared).run() }
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        if action.shouldPerformDownload { decisionHandler(.download);return }
        let url=action.request.url
        if action.targetFrame?.isMainFrame == true { decisionHandler(url == Bundle.main.url(forResource:"VSIS",withExtension:"html") ? .allow : .cancel) } else {decisionHandler(["blob","about"].contains(url?.scheme ?? "") ? .allow : .cancel)}
    }
    func webView(_ webView:WKWebView,navigationAction:WKNavigationAction,didBecome download:WKDownload){downloads.insert(download);download.delegate=self}
    func download(_ download:WKDownload, decideDestinationUsing response:URLResponse, suggestedFilename:String,completionHandler:@escaping (URL?)->Void){
        let p=NSSavePanel()
        p.nameFieldStringValue=suggestedFilename
        completionHandler(p.runModal() == .OK ? p.url : nil)
    }
    func downloadDidFinish(_ download:WKDownload){downloads.remove(download)}
    func download(_ download:WKDownload,didFailWithError error:Error,resumeData:Data?){downloads.remove(download)}
}
let app = NSApplication.shared
let workspace = Workspace()
app.setActivationPolicy(.regular)
app.delegate = workspace
app.run()

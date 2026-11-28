// Headless WebKit check for the page scripts: scripts/web-check.sh reader <article URL> | video <YouTube id>
import AppKit
import WebKit

final class H: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var messages: [[String: Any]] = []
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        if let b = m.body as? [String: Any] { messages.append(b) }
    }
}
let app = NSApplication.shared
let h = H()
func makeWeb(hide: [String: [String]] = [:]) -> WKWebView {
    let cfg = WKWebViewConfiguration()
    cfg.websiteDataStore = .nonPersistent()
    cfg.mediaTypesRequiringUserActionForPlayback = []
    cfg.userContentController.add(h, name: "smartaf")
    cfg.userContentController.add(h, name: "smartafVideo")
    cfg.userContentController.addUserScript(WKUserScript(source: Scripts.hiddenStyle(hide), injectionTime: .atDocumentStart, forMainFrameOnly: true))
    cfg.userContentController.addUserScript(WKUserScript(source: Scripts.videoHook(lang: "de"), injectionTime: .atDocumentStart, forMainFrameOnly: false))
    let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: cfg)
    let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.borderless], backing: .buffered, defer: false)
    win.contentView = w
    win.orderBack(nil)
    return w
}
func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

Task { @MainActor in
    let mode = CommandLine.arguments[1]
    if mode == "blocks" {
        let w = makeWeb()
        w.load(URLRequest(url: URL(string: CommandLine.arguments[2])!))
        await wait(8)
        let r = try? await w.evaluateJavaScript(Scripts.readability) as? String
        print("BLOCKS:", r.map { String($0.count) + " " + String($0.suffix(300)) } ?? "nil")
    } else if mode == "mark" {
        let w = makeWeb()
        w.loadHTMLString("<html><body><p>The printing press changed Europe. It spread ideas fast.</p><p>Second paragraph here.</p><script>\(Scripts.readerSelection)</script></body></html>", baseURL: nil)
        await wait(2)
        _ = try? await w.evaluateJavaScript("smartafMark(\(Scripts.jsonArray(["changed Europe. It spread", "Second paragraph"])))")
        let n = try? await w.evaluateJavaScript("[].filter.call(document.querySelectorAll('span,font'),function(e){return (e.style.backgroundColor||'').indexOf('255')>=0}).map(function(e){return e.textContent}).join('|')")
        print("MARKED:", n ?? "nil")
    } else if mode == "reader" {
        let w = makeWeb(hide: ["theconversation.com": ["header"]])
        w.load(URLRequest(url: URL(string: CommandLine.arguments[2])!))
        await wait(8)
        let js = "(function(){\(ReadabilityJS.source)\n;try{var a=new Readability(document.cloneNode(true)).parse();return a?JSON.stringify({title:a.title,len:a.textContent.length,start:a.textContent.trim().slice(0,160)}):'null'}catch(e){return 'ERR '+e}})()"
        print("READER:", (try? await w.evaluateJavaScript(js)) as? String ?? "nil")
        print("HIDDEN header display:", (try? await w.evaluateJavaScript("var h=document.querySelector('header'); h?getComputedStyle(h).display:'no header'")) ?? "nil")
        _ = try? await w.evaluateJavaScript(Scripts.pick)
        let sel = try? await w.evaluateJavaScript("""
        (function(){ var el=document.querySelector('footer')||document.querySelector('aside')||document.querySelector('nav');
          el.dispatchEvent(new MouseEvent('mouseover',{bubbles:true})); el.dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true})); return el.tagName; })()
        """)
        await wait(1)
        print("PICKED:", sel ?? "nil", h.messages.filter { ($0["type"] as? String) == "hide" })
        if let s = h.messages.last?["selector"] as? String {
            print("SELECTOR matches:", (try? await w.evaluateJavaScript("document.querySelectorAll(\(Scripts.json(["s": [s]]).dropFirst(5).dropLast(1))).length")) ?? "nil")
        }
    } else {
        let w = makeWeb()
        let vid = CommandLine.arguments[2]
        let src = "https://www.youtube-nocookie.com/embed/\(vid)?hl=de&rel=0&playsinline=1&autoplay=1&mute=1"
        let html = "<!doctype html><html><body style='margin:0'><iframe id='p' src='\(src)' style='width:1000px;height:560px;border:0' allow='autoplay; encrypted-media' referrerpolicy='strict-origin-when-cross-origin'></iframe><script>function smartafSeek(t){document.getElementById('p').contentWindow.postMessage({smartafSeek:t},'*');}</script></body></html>"
        w.loadHTMLString(html, baseURL: URL(string: "https://smartaf.local/"))
        await wait(15)
        let times = h.messages.filter { ($0["type"] as? String) == "time" }
        print("TIME messages:", times.count, times.last ?? [:])
        _ = try? await w.evaluateJavaScript("smartafSeek(60)")
        await wait(3)
        print("after seek:", h.messages.filter { ($0["type"] as? String) == "time" }.last ?? [:])
        let caps = h.messages.filter { ($0["type"] as? String) == "captions" }
        print("CAPTIONS:", caps.count, caps.first?["lang"] ?? "", (caps.first?["body"] as? String)?.prefix(80) ?? "")
        print("TRACKS:", h.messages.filter { ($0["type"] as? String) == "tracks" }.first?["list"] ?? "none")
    }
    exit(0)
}
app.run()

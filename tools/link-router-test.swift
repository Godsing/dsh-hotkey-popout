// Regression check for the floating panel's link router.
//
// Run:  xcrun swiftc -O -o /tmp/link-router-test tools/link-router-test.swift
//       /tmp/link-router-test
//
// It reproduces the injected capture-phase handler inside a real WKWebView and
// asserts that external links reach WKUIDelegate (which hands them to the
// system browser) while same-origin links stay untouched.
//
import AppKit
import WebKit

// End-to-end check of the floating panel's link router:
//   injected capture-phase click handler → window.open → WKUIDelegate
// Reports which URLs reached the delegate.
final class Probe: NSObject, WKNavigationDelegate, WKUIDelegate {
    var intercepted: [String] = []

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url?.absoluteString {
            intercepted.append(url)
        }
        return nil
    }
}

let script = """
window.__DSHP_WINDOW__ = true;
(function () {
  if (window.__DSHP_LINK_ROUTER__) return;
  window.__DSHP_LINK_ROUTER__ = true;
  window.addEventListener('click', function (event) {
    if (event.defaultPrevented) return;
    if (event.button !== 0) return;
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    var node = event.target;
    while (node && node.nodeType === 1) {
      if (node.tagName === 'A' && node.getAttribute('href')) break;
      node = node.parentNode;
    }
    if (!node || node.nodeType !== 1) return;
    var url;
    try { url = new URL(node.href, location.href); } catch (error) { return; }
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return;
    if (url.host === location.host) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    window.open(url.href, '_blank', 'noopener,noreferrer');
  }, true);
})();
"""

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let configuration = WKWebViewConfiguration()
configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
configuration.userContentController.addUserScript(WKUserScript(
    source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))

let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), configuration: configuration)
let probe = Probe()
web.navigationDelegate = probe
web.uiDelegate = probe
let window = NSWindow(contentRect: web.frame, styleMask: [.borderless], backing: .buffered, defer: false)
window.contentView = web

// A page that mimics the app: one external anchor, one same-origin anchor.
let html = """
<html><body>
<a id="ext" href="https://www.huawei.com/cn/news/2025/9/hc-xu-keynote-speech">external</a>
<a id="ext2" href="https://m.jiemian.com/article/15045742.html">external2</a>
<a id="same" href="/local">same</a>
</body></html>
"""
web.loadHTMLString(html, baseURL: URL(string: "http://127.0.0.1:52202/"))

DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
    web.evaluateJavaScript("document.getElementById('ext').click();") { _, _ in
        web.evaluateJavaScript("document.getElementById('ext2').click();") { _, _ in
            web.evaluateJavaScript("document.getElementById('same').click();") { _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    print("delegate received: \(probe.intercepted)")
                    let ok = probe.intercepted.count == 2
                    print(ok ? "PASS: both external links routed, same-origin skipped"
                             : "FAIL: unexpected routing")
                    exit(ok ? 0 : 1)
                }
            }
        }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { print("timeout"); exit(1) }
app.run()

import AppKit
import WebKit

/// WKWebView mit „Markieren“ im Kontextmenü, wenn Text ausgewählt ist.
final class ReaderWebView: WKWebView {
    var onMarkRequest: ((_ withNote: Bool) -> Void)?
    /// Auswahl ins eigene Glossar übernehmen
    var onGlossaryRequest: (() -> Void)?
    var hasSelection = false

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard hasSelection, onMarkRequest != nil else { return }
        let note = ClosureMenuItem(title: "Markieren mit Notiz …") { [weak self] in self?.onMarkRequest?(true) }
        let mark = ClosureMenuItem(title: "Markieren") { [weak self] in self?.onMarkRequest?(false) }
        menu.insertItem(.separator(), at: 0)
        if let g = onGlossaryRequest { menu.insertItem(ClosureMenuItem(title: "Ins Glossar") { g() }, at: 0) }
        menu.insertItem(note, at: 0)
        menu.insertItem(mark, at: 0)
    }

    /// Hilfsskript im Lesemodus: Auswahl markieren und gespeicherte Markierungen wieder anzeigen.
    static let markScript = """
    window.smartaf = (function(){
      function textNodes(range){
        var root = range.commonAncestorContainer;
        if (root.nodeType === 3) return [root];
        var out = [], w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
        while (w.nextNode()) { if (range.intersectsNode(w.currentNode) && w.currentNode.nodeValue.trim().length) out.push(w.currentNode); }
        return out;
      }
      function wrap(range){
        textNodes(range).forEach(function(n){
          var s = (n === range.startContainer) ? range.startOffset : 0;
          var e = (n === range.endContainer) ? range.endOffset : n.nodeValue.length;
          if (e <= s) return;
          var r = document.createRange(); r.setStart(n, s); r.setEnd(n, e);
          var m = document.createElement('mark'); m.className = 'smartaf';
          try { r.surroundContents(m); } catch(err) {}
        });
      }
      return {
        hasSelection: function(){ var s = window.getSelection(); return !!(s && !s.isCollapsed && s.toString().trim().length); },
        markSelection: function(){
          var s = window.getSelection(); if (!s || s.rangeCount === 0 || s.isCollapsed) return '';
          var text = s.toString(); wrap(s.getRangeAt(0)); s.removeAllRanges(); return text;
        },
        mark: function(quote){
          var parts = quote.split(/\\n+/).map(function(p){ return p.trim(); }).filter(function(p){ return p.length > 0; });
          parts.forEach(function(p){
            window.getSelection().removeAllRanges();
            if (window.find(p, false, false, false, false, false, false)) { wrap(window.getSelection().getRangeAt(0)); }
          });
          window.getSelection().removeAllRanges(); window.scrollTo(0, 0);
        }
      };
    })();
    document.addEventListener('selectionchange', function(){
      try { window.webkit.messageHandlers.smartafSel.postMessage(window.smartaf.hasSelection()); } catch(e) {}
    });
    """
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func fire() { handler() }
}

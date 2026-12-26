#if DEBUG && targetEnvironment(simulator)
import UIKit
import WebKit

/// Only in simulator test builds. Saves notes to ios/layout-log so the rules in filter.js can be
/// fixed without guessing:
///   home, search, post  an outline of that page
///   player              what surrounds the video when a reel fills the screen, also over a chat
///   trail               which kind of page was open when, how many posts it had loaded,
///                       and whether the player moved on
/// The notes list element types, sizes and kinds of address. They have no names, text or pictures.
extension Browser {

    func keepLayoutLog() async {
        var trail: [String] = []
        var lastState = ""
        var seconds = 0

        while true {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            seconds += 1

            if let state = await answer("state()"), state != lastState {
                lastState = state
                trail.append("\(Date().formatted(date: .omitted, time: .standard))  \(state)")
                save(trail.suffix(300).joined(separator: "\n"), as: "trail")
            }
            if let player = await answer("playerOutline()") {
                save(player, as: "player")
            }
            if seconds % 4 == 0, let page = await answer("pageOutline()"),
               let name = page.split(separator: "\n").first {
                save(page, as: String(name))
            }
        }
    }

    private func answer(_ question: String) async -> String? {
        let script = "(() => { \(Browser.tools)\n return \(question); })()"
        let text = try? await web.evaluateJavaScript(script) as? String
        return text?.isEmpty == false ? text : nil
    }

    private func save(_ text: String, as name: String) {
        let folder = URL(fileURLWithPath: #filePath) // ios/StoriesAndChats/LayoutLog.swift
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("layout-log")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? text.write(to: folder.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }

    private static let tools = #"""
    const menu = ['/', '/explore/', '/explore/search/', '/reels/', '/direct/inbox/'];
    const kind = (href) => menu.includes(href) ? href
      : (href.match(/\/(stories|p|reel|reels|explore|direct)\//) || ['/other/'])[0];

    const words = ['direct', 't', 'inbox', 'requests', 'reel', 'reels', 'p', 'stories', 'explore',
      'search', 'audio', 'accounts', 'comments'];
    const address = () => location.pathname.split('/')
      .map((part) => !part || words.includes(part) ? part : '*').join('/');

    const describe = (el) => {
      const style = getComputedStyle(el), box = el.getBoundingClientRect(), notes = [el.localName];
      if (el.getAttribute('role')) notes.push('role=' + el.getAttribute('role'));
      if (el.dataset.pagelet) notes.push('pagelet=' + el.dataset.pagelet);
      if (el.localName === 'a') notes.push('to ' + kind(el.getAttribute('href') || ''));
      if (el.localName === 'input') notes.push('type=' + el.type);
      if (el.getAttribute('aria-disabled') === 'true') notes.push('disabled');
      if (el.matches('[data-filter-hide], [data-filter-unseen]')) notes.push('HIDDEN BY FILTER');
      else if (style.display === 'none') notes.push('display none');
      if (el.hasAttribute('data-filter-hold')) notes.push('FROZEN BY FILTER');
      if (style.position === 'fixed') notes.push('fixed');
      if (style.transform !== 'none') notes.push('transform');
      if (/auto|scroll/.test(style.overflowX + style.overflowY)) notes.push(`scrolls ${style.overflowX}/${style.overflowY}`);
      if (style.overflowY !== 'visible' && el.scrollHeight > el.clientHeight + 1) {
        notes.push(`scrolled ${Math.round(el.scrollTop)} of ${el.scrollHeight - el.clientHeight}`);
      }
      if (style.scrollSnapType !== 'none') notes.push('snap ' + style.scrollSnapType);
      return `${notes.join(' ')} ${Math.round(box.width)}x${Math.round(box.height)} at ${Math.round(box.x)},${Math.round(box.y)}`;
    };

    const outline = (root) => {
      const lines = [];
      const walk = (el, depth) => {
        if (lines.length > 500 || ['script', 'style', 'link', 'br'].includes(el.localName)) return;
        const line = describe(el);
        if (/^(div|span|section) \d/.test(line) && el.children.length === 1) return walk(el.children[0], depth);
        lines.push(' '.repeat(depth) + line);
        if (el.localName === 'svg' || line.includes('HIDDEN BY FILTER')) return;
        for (const child of el.children) walk(child, depth + 1);
      };
      walk(root, 0);
      return lines.join('\n');
    };

    const isPost = () => /\/(reels?|p)\/[^/]/.test(location.pathname);

    const pageOutline = () => {
      const path = location.pathname;
      const page = path === '/' ? 'home' : path.startsWith('/explore/') ? 'search' : isPost() ? 'post' : '';
      return page && `${page}\naddress ${address()}, window ${innerWidth}x${innerHeight}\n${outline(document.body)}`;
    };

    // A video as wide as the screen that isn't in an ordinary post.
    const playerVideo = () => [...document.querySelectorAll('video')].find((video) => {
      const box = video.getBoundingClientRect();
      const isWide = box.width > innerWidth * 0.8 && box.bottom > 0 && box.top < innerHeight;
      return isWide && !(isPost() && video.closest('article'));
    });

    const playerOutline = () => {
      const video = playerVideo();
      if (!video || location.pathname.startsWith('/stories/')) return '';
      const lines = [`address ${address()}, window ${innerWidth}x${innerHeight}`, 'from the video outwards:'];
      for (let el = video; el; el = el.parentElement) {
        const family = el.parentElement ? [...el.parentElement.children] : [el];
        lines.push(`${describe(el)} | ${family.indexOf(el) + 1} of ${family.length}`);
      }
      return lines.join('\n');
    };

    const state = () => {
      const notes = [address()];
      const video = playerVideo();
      const memory = window.__layoutLog || (window.__layoutLog = { videos: 0 });
      if (video) {
        if (memory.video !== video || memory.source !== video.currentSrc) memory.videos += 1;
        memory.video = video;
        memory.source = video.currentSrc;
        notes.push(`player open, video number ${memory.videos}`);
        for (let el = video.parentElement; el; el = el.parentElement) {
          if (el.scrollHeight > el.clientHeight + 1 && getComputedStyle(el).overflowY !== 'visible') {
            notes.push(`${el.hasAttribute('data-filter-hold') ? 'frozen' : 'free'} list at screen ${Math.round(el.scrollTop / innerHeight)}`);
          }
        }
      }
      const posts = document.querySelectorAll('main article').length;
      const tiles = document.querySelectorAll('main :is(a[href*="/p/"], a[href*="/reel/"])').length;
      if (posts) notes.push(`posts ${posts}`);
      else if (location.pathname.startsWith('/explore/')) notes.push(`tiles ${tiles}`);
      return notes.join(', ');
    };
    """#
}
#endif

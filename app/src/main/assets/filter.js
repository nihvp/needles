// This file decides what you see. It runs on instagram.com before the site's own code.
//
// It only changes what is shown on your screen, and stops a few pages and swipes.
// It never sends or collects anything.
//
// If Instagram changes its design and something reappears, this is the file to fix.
// The Android and iPhone apps both use it, so a fix here fixes both.

(() => {
  'use strict';
  if (location.hostname !== 'www.instagram.com') return;
  if (window.top !== window || window.__filterLoaded) return;
  window.__filterLoaded = true;

  const MESSAGES = '/direct/inbox/';
  const SEARCH = '/explore/search/';

  const REELS_BUTTON = 'a[href="/reels/"]';
  const SEARCH_BUTTON = 'a[href="/explore/"], a[href="/explore/search/"]';
  const MENU = `a[href="/"], a[href^="${MESSAGES}"]`; // whatever holds one of these is never hidden
  const POSTS = 'a[href*="/p/"], a[href*="/reel/"]';
  const OTHER_LINKS = 'a:not([href*="/p/"], [href*="/reel/"])';

  const sheet = new CSSStyleSheet();
  sheet.replaceSync(`
    [data-filter-hide], ${REELS_BUTTON} { display: none !important; }
    [data-filter-hold] { overflow-y: hidden !important; touch-action: pan-x pinch-zoom !important; }

    /* Hidden posts keep their place and height. Without those, Instagram thinks you have reached
       the end, and loads more posts for as long as the page is open. They start one screen
       further down, so nothing in them plays. */
    [data-filter-unseen] { visibility: hidden !important; opacity: 0 !important; }
    :not([data-filter-unseen]) + [data-filter-unseen],
    article[data-filter-unseen]:first-child { margin-top: 100vh !important; }

    /* The same from the first moment, before the code below has found them. */
    html[data-filter-page="home"] main article:not([data-filter-welcome]),
    html[data-filter-page="search"] main :is(${POSTS}) { visibility: hidden !important; }
  `);

  const holds = (el, selector) => el.matches(selector) || el.querySelector(selector) !== null;

  // ---- Pages ----

  const currentPath = () => location.pathname.replace(/\/*$/, '/');

  // The reel in an address like /reel/ABC/, /reels/ABC/ or /someone/reel/ABC/.
  function reelIn(path) {
    const match = path.match(/^(?:\/[^/]+)?\/reels?\/([^/]+)/);
    return match && match[1] !== 'audio' ? match[1] : null;
  }

  function pageType(path) {
    if (path === '/') return 'home';
    if (path === '/explore/' || path.startsWith(SEARCH)) return 'search';
    return reelIn(path) || /^(?:\/[^/]+)?\/p\/[^/]+/.test(path) ? 'post' : 'other';
  }

  // Set if hiding posts ever makes Instagram load more and more of them. See tidy().
  let hasGivenUp = false;
  const currentPage = () => (hasGivenUp ? 'other' : pageType(currentPath()));

  // Where to go instead of a page that is never shown, or null if the page is fine.
  function detour(path) {
    if (path === '/reels/' || path.startsWith('/reels/audio/')) return MESSAGES;
    if (path.startsWith('/explore/') && pageType(path) !== 'search') return SEARCH;
    return null;
  }

  // ---- What to hide ----

  // Something Instagram itself tells or asks you, such as "was this you?", is never hidden.
  // Its upload buttons are forms with role="presentation". Those don't count.
  const NOTICE = '[role="dialog"], [role="alertdialog"], [role="alert"], form:not([role="presentation"]), a[href^="/accounts/"], a[href^="/challenge/"]';
  const isNotice = (el) => holds(el, NOTICE) && !holds(el, 'article');

  // Everything after `el`, level by level up to `top`, that matches `test` and isn't a notice.
  function after(el, top, test) {
    const found = [];
    for (; el && el !== top; el = el.parentElement) {
      for (let next = el.nextElementSibling; next; next = next.nextElementSibling) {
        if (test(next) && !isNotice(next)) found.push(next);
      }
    }
    return found;
  }

  function findStoryBar(main) {
    const named = main.querySelector('[data-pagelet="story_tray"]');
    if (named) return named;

    // A story has a ring drawn on a <canvas>, above the first post. Take the largest
    // block around the ring that doesn't reach the posts.
    const ring = main.querySelector('canvas');
    const post = main.querySelector('article');
    const ringIsFirst = ring && post
      && ring.compareDocumentPosition(post) & Node.DOCUMENT_POSITION_FOLLOWING;
    if (!ringIsFirst) return null;
    let bar = ring;
    while (bar.parentElement !== main && !bar.parentElement.contains(post)) bar = bar.parentElement;
    return bar;
  }

  // Until you log in, Home is a welcome page with a Log in button, in an <article> like a post's.
  // Unlike a post, it has no date, no video and no link to anyone.
  const isWelcome = (el) => holds(el, 'button, [role="button"], form, a[href^="/accounts/"]')
    && !holds(el, 'time, video, canvas, a[href^="/"]:not([href^="/accounts/"])');

  // Home: everything below the story bar. While Instagram is still loading that, the posts themselves.
  function postsOnHome(main) {
    const bar = findStoryBar(main);
    if (!bar) return [...main.querySelectorAll('article')].filter((el) => !isWelcome(el));
    const partOfStories = (el) => !holds(el, 'article') && holds(el, 'canvas, a[href^="/stories/"]');
    return after(bar, main, (el) => !holds(el, MENU) && !partOfStories(el));
  }

  // Search: the grid of posts, and whatever loads more of them.
  function postsOnSearch(main) {
    const post = main.querySelector(POSTS);
    if (!post) return [];
    const spare = (el) => holds(el, `input, ${OTHER_LINKS}`);
    let grid = post;
    while (grid.parentElement !== main && !spare(grid.parentElement)) grid = grid.parentElement;
    return [grid, ...after(grid, main, (el) => !spare(el))];
  }

  // An opened post or reel: any other posts below it.
  function postsBelowPost(main) {
    const post = main.querySelector('article');
    const leadsOn = (el) => holds(el, `article, video, ${POSTS}`) && !holds(el, MENU);
    return post ? after(post, main.parentElement, leadsOn) : [];
  }

  // The menu: the Reels button together with its slot, so the others spread out evenly.
  // If the menu has no search button, the slot gets one.
  function hideInMenu() {
    const found = [];
    for (const button of document.querySelectorAll(REELS_BUTTON)) {
      if (!button.querySelector('svg')) continue; // "@reels" in a message or caption, not the menu
      const links = (el) => el.querySelectorAll('a:not([data-filter-button])').length;
      let slot = button;
      while (slot.parentElement && links(slot.parentElement) < 2) slot = slot.parentElement;
      const menu = slot.parentElement;
      // Until you log in, the menu's Home button leads to /?nb=l instead of /.
      if (!menu || !holds(menu, `${MENU}, a[href^="/?"]`) || holds(slot, 'main')) continue;

      if (menu.querySelector(`:is(${SEARCH_BUTTON}):not([data-filter-button])`)) found.push(slot);
      else if (!slot.querySelector('[data-filter-button]')) addSearchButton(slot, menu);
    }
    return found;
  }

  function addSearchButton(slot, menu) {
    const draw = (name, attributes) => {
      const shape = document.createElementNS('http://www.w3.org/2000/svg', name);
      for (const key in attributes) shape.setAttribute(key, attributes[key]);
      return shape;
    };
    const icon = draw('svg', {
      width: 24, height: 24, viewBox: '0 0 24 24',
      fill: 'none', stroke: 'currentColor', 'stroke-width': 2, 'stroke-linecap': 'round',
    });
    icon.append(draw('circle', { cx: 11, cy: 11, r: 7.5 }), draw('path', { d: 'M16.5 16.5 21.5 21.5' }));

    const button = document.createElement('a');
    button.href = SEARCH;
    button.dataset.filterButton = '';
    button.setAttribute('aria-label', 'Search');
    button.append(icon);
    Object.assign(button.style, {
      display: 'flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '44px',
    });
    slot.append(button);

    // Match the color and height of the icons next to it.
    const neighbour = menu.querySelector(`:is(${MENU}) svg`);
    if (!neighbour) return;
    const middle = (el) => { const box = el.getBoundingClientRect(); return box.top + box.height / 2; };
    button.style.color = getComputedStyle(neighbour).color;
    button.style.transform = `translateY(${middle(neighbour) - middle(icon)}px)`;
  }

  // ---- The reel player ----

  // Besides ordinary posts, Instagram has a full-screen player that goes on to the next reel
  // when you swipe up. It can open anywhere, also on top of a chat, so it is recognised by how
  // it looks: a video that fills the screen, or sits in a list that snaps from one to the next.
  // While it is open that list is frozen and swiping up does nothing,
  // except in the comments or a long caption.

  const scrolls = (el) => el.scrollHeight > el.clientHeight + 1
    && /auto|scroll/.test(getComputedStyle(el).overflowY);

  // Returns the page and everything else that scrolls around the player's video,
  // or null if no player is open.
  function findPlayer() {
    const path = currentPath();
    if (path.startsWith('/stories/')) return null;
    for (const video of document.querySelectorAll('video')) {
      const box = video.getBoundingClientRect();
      const isInView = box.width > 0 && box.bottom > innerHeight / 4 && box.top < innerHeight * 3 / 4;
      if (!isInView || getComputedStyle(video).visibility === 'hidden') continue;

      const lists = [document.documentElement];
      for (let el = video.parentElement; el !== document.documentElement; el = el.parentElement) {
        if (el.hasAttribute('data-filter-hold') || scrolls(el)) lists.push(el);
      }
      const snaps = lists.some((el) => /^(y|both|block)/.test(getComputedStyle(el).scrollSnapType));
      const fillsScreen = box.width > innerWidth * 0.9 && box.height > innerHeight * 0.6;
      const isPost = pageType(path) === 'post' && video.closest('article');
      if (snaps || (fillsScreen && !isPost)) return lists;
    }
    return null;
  }

  // On Home and Search only hidden posts are left to scroll to, until you type in the search box.
  function isNothingToScroll() {
    if (!document.querySelector('[data-filter-unseen]')) return false;
    const boxes = [...document.querySelectorAll('input:is([type="search"], [type="text"], :not([type]))')];
    return currentPage() === 'home' || !boxes.some((box) => box.value || box === document.activeElement);
  }

  function updateHold() {
    const player = findPlayer();
    const isStill = !player && isNothingToScroll();
    markOnly('data-filter-hold', player || (isStill ? [document.documentElement] : []));
    if (isStill && scrollY > 0) scrollTo({ top: 0, behavior: 'instant' });

    // A player can follow the finger through touch events or pointer events, so stop both.
    const change = player ? 'addEventListener' : 'removeEventListener';
    for (const type of ['touchmove', 'touchend', 'pointermove', 'pointerup']) {
      window[change](type, stopSwipe, { capture: true, passive: false });
    }
    window[change]('wheel', stopWheel, { capture: true, passive: false });
  }

  // The finger on the screen. It is tapping until it has moved 10 px. Which way it went
  // first then counts until it lifts.
  let finger = { x: 0, y: 0, does: 'tap' };

  window.addEventListener('pointerdown', (event) => {
    if (event.isPrimary) finger = { x: event.clientX, y: event.clientY, does: 'tap' };
    else finger.does = 'pinch';
    updateHold();
  }, true);
  for (const type of ['playing', 'focusin', 'focusout']) window.addEventListener(type, updateHold, true);

  function stopSwipe(event) {
    if (event.pointerType === 'mouse' || scrollsOnItsOwn(event.target)) return;
    const point = event.changedTouches ? event.changedTouches[0] : event;
    const x = point.clientX - finger.x;
    const y = point.clientY - finger.y;
    if (finger.does === 'tap' && Math.hypot(x, y) > 10) {
      finger.does = Math.abs(x) > Math.abs(y) ? 'swipe sideways' : y < 0 ? 'swipe up' : 'swipe down';
    }
    const isLifted = event.type === 'touchend' || event.type === 'pointerup';
    const isWobble = finger.does === 'tap' && !isLifted;
    if (finger.does !== 'swipe up' && !isWobble) return;
    if (!isWobble && event.cancelable) event.preventDefault();
    event.stopImmediatePropagation();
  }

  function stopWheel(event) {
    const goesOn = event.deltaY > 0 && event.deltaY > Math.abs(event.deltaX);
    if (!goesOn || scrollsOnItsOwn(event.target)) return;
    if (event.cancelable) event.preventDefault();
    event.stopImmediatePropagation();
  }

  // True inside anything that scrolls separately from the video.
  function scrollsOnItsOwn(target) {
    let el = target.nodeType === Node.ELEMENT_NODE ? target : target.parentElement;
    const popup = el && el.closest('[role="dialog"]');
    if (popup && !popup.querySelector('video')) return true;
    for (; el && el !== document.body; el = el.parentElement) {
      if (scrolls(el)) return !el.querySelector('video');
    }
    return false;
  }

  // ---- Keeping up with the page ----

  // Tells the styles at the top which page this is.
  function markPage() {
    if (!document.adoptedStyleSheets.includes(sheet)) {
      document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
    }
    if (document.documentElement) {
      document.documentElement.dataset.filterPage = currentPage();
    }
  }

  // Puts `mark` on these elements and takes it off all others.
  function markOnly(mark, elements) {
    for (const el of document.querySelectorAll(`[${mark}]`)) {
      if (!elements.includes(el)) el.removeAttribute(mark);
    }
    for (const el of elements) {
      if (!el.hasAttribute(mark)) el.setAttribute(mark, '');
    }
  }

  // Far more than Instagram loads for someone who isn't scrolling, which is about 4 posts on Home.
  const isLoadingOnAndOn = (main) => main.parentElement.querySelectorAll('article').length > 25
    || main.querySelectorAll(POSTS).length > 200;

  function tidy() {
    const page = currentPage();
    const main = document.querySelector('main');
    const find = { home: postsOnHome, search: postsOnSearch, post: postsBelowPost }[page];
    const posts = main && find ? find(main) : [];
    markOnly('data-filter-welcome', page === 'home' && main ? [...main.querySelectorAll('article')].filter(isWelcome) : []);

    // Showing the posts is better than letting them load on and on where you can't see it.
    if (posts.length && isLoadingOnAndOn(main)) {
      hasGivenUp = true;
      markPage();
      tidy();
      return;
    }
    markOnly('data-filter-unseen', page === 'post' ? [] : posts);
    markOnly('data-filter-hide', [...hideInMenu(), ...(page === 'post' ? posts : [])]);
    openSearchBoxIfMissing(main);
    updateHold();
  }

  // Explore may come without a search box you can type in. Its search page has one.
  // The note in sessionStorage makes sure this can't go back and forth.
  function openSearchBoxIfMissing(main) {
    if (pageType(currentPath()) !== 'search') {
      sessionStorage.removeItem('filterSearch');
    } else if (currentPath() === '/explore/' && main && main.querySelector(POSTS)
        && !document.querySelector('input') && !sessionStorage.getItem('filterSearch')) {
      sessionStorage.setItem('filterSearch', 'tried');
      location.replace(SEARCH);
    }
  }

  let openReel = null;

  function onPageChange() {
    const path = currentPath();
    const target = detour(path);
    if (target) {
      location.replace(target);
      return;
    }
    const reel = reelIn(path);
    if (reel && openReel && reel !== openReel) {
      history.back(); // got to the next reel some other way
      return;
    }
    openReel = reel;
    markPage();
    tidy();
  }

  // Instagram moves between pages without reloading, so listen for that too.
  for (const name of ['pushState', 'replaceState']) {
    const original = history[name];
    history[name] = function (...args) {
      original.apply(this, args);
      onPageChange();
    };
  }
  window.addEventListener('popstate', onPageChange);

  // Instagram keeps adding to the page while you use it. Mark the page at once so posts
  // never flash up, and tidy at most once per frame.
  let queued = false;
  new MutationObserver(() => {
    markPage();
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => {
      queued = false;
      tidy();
    });
  }).observe(document, { childList: true, subtree: true });

  onPageChange();
})();

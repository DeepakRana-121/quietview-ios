// Runs in every YouTube page before the page itself.
(() => {
    if (!location.hostname.endsWith('youtube.com')) { return; }

    // Hide Shorts
    const short = '[href^="/shorts/"]';
    const style = document.createElement('style');
    style.textContent = `
        ytm-pivot-bar-item-renderer:has(.pivot-shorts, [href="/shorts"]),
        ytm-reel-shelf-renderer,
        ytm-reel-item-renderer,
        ytm-shorts-lockup-view-model,
        grid-shelf-view-model:has(${short}),
        ytm-rich-section-renderer:has(${short}),
        ytm-rich-item-renderer:has(${short}),
        ytm-video-with-context-renderer:has(${short}),
        ytm-grid-video-renderer:has(${short}),
        ${short} { display: none !important; }`;
    document.documentElement.append(style);

    // Background sound: YouTube pauses a video when it sees that the app left the screen
    const isHidden = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden').get;
    Object.defineProperty(document, 'hidden', { get: () => false });
    Object.defineProperty(document, 'visibilityState', { get: () => 'visible' });
    let changed = 0;
    addEventListener('visibilitychange', event => {
        event.stopImmediatePropagation();
        changed = Date.now();
    }, true);
    // iOS pauses it too, once, just after the app left the screen. A later pause comes from the user.
    addEventListener('pause', event => {
        if (isHidden.call(document) && Date.now() - changed < 3000) { event.target.play().catch(() => {}); }
    }, true);
})();

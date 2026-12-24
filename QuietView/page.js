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
    // iOS pauses it too, just before or after the page is hidden. A pause at another time comes from the user.
    let hiddenAt = 0, pausedAt = 0, video;
    const goOn = () => {
        if (isHidden.call(document) && Math.abs(hiddenAt - pausedAt) < 2000) { video.play().catch(() => {}); }
    };
    addEventListener('visibilitychange', event => {
        event.stopImmediatePropagation();
        hiddenAt = Date.now();
        goOn();
    }, true);
    addEventListener('pause', event => {
        video = event.target;
        pausedAt = Date.now();
        goOn();
    }, true);

    // YouTube starts the next video only when its own autoplay switch is on, and only after a long countdown
    addEventListener('ended', event => {
        const player = document.getElementById('movie_player');
        if (!player?.contains(event.target)) { return; }
        // In the background iOS stops the app soon after the sound ends
        setTimeout(() => {
            // Not when the user or a playlist has already moved on
            const same = event.target.ended && location.search.includes(player.getVideoData().video_id);
            if (same) { player.nextVideo(); }
        }, isHidden.call(document) ? 500 : 3000);
    }, true);
})();

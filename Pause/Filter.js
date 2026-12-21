// ==UserScript==
// @name         Pause
// @version      1.0
// @description  Hide Instagram Reels and YouTube Shorts, and slow down X.
// @match        https://*.instagram.com/*
// @match        https://*.youtube.com/*
// @match        https://*.x.com/*
// @match        https://*.twitter.com/*
// @run-at       document-start
// @grant        none
// ==/UserScript==
(() => {
  'use strict';
  if (window !== top) return;
  const waitSeconds = 15, sessionSeconds = 120;
  const ig = /(^|\.)instagram\.com$/.test(location.hostname);
  const yt = /(^|\.)youtube\.com$/.test(location.hostname);
  const x = /(^|\.)(x|twitter)\.com$/.test(location.hostname);
  if (!ig && !yt && !x) return;
  function start() {
    if (!document.documentElement) return setTimeout(start, 20);
    if (!x) {
      const css = document.createElement('style');
      css.textContent = (ig ? `
        a[href^="/reels/"],a[href="/reels"],a[href^="/reel/"],
        a[href^="https://www.instagram.com/reels/"],
        :is(a,button,[role="button"]):has(svg[aria-label="Reels" i]),
        nav [aria-label="Reels" i],a[aria-label="Reels" i]` : `
        a[href^="/shorts"],a[href^="https://www.youtube.com/shorts/"],
        a[href^="https://m.youtube.com/shorts/"],
        ytm-reel-shelf-renderer,ytd-reel-shelf-renderer,
        ytm-shorts-lockup-view-model,ytm-shorts-lockup-view-model-v2,
        ytd-rich-section-renderer:has(ytd-rich-shelf-renderer[is-shorts]),
        ytm-pivot-bar-item-renderer:has([aria-label^="Shorts" i]),
        :is(ytm-pivot-bar-item-renderer,ytm-rich-item-renderer,ytd-rich-item-renderer,
        ytd-guide-entry-renderer,ytd-mini-guide-entry-renderer):has(a[href^="/shorts"]),
        [role="tab"][aria-label="Shorts" i],button[aria-label="Shorts" i]`)
        + '{display:none!important}';
      document.documentElement.append(css);
      const check = () => {
        if ((ig ? /^\/reels?(\/|$)/i : /^\/shorts(\/|$)/i).test(location.pathname))
          location.replace('/');
      };
      check();
      setInterval(check, 350);
      return;
    }
    const gate = document.createElement('dialog');
    gate.style.cssText = 'border:none;padding:0;background:#102e29;color:#faf6e9;width:100vw;height:100dvh;max-width:none;max-height:none;margin:0';
    const root = gate.attachShadow ? document.createElement('div') : null;
    gate.append(root);
    const panel = root.attachShadow({mode:'closed'});
    panel.innerHTML = `<main style="height:100dvh;display:grid;place-content:center;padding:0 28px;text-align:center;font:17px system-ui">
      <div style="letter-spacing:5px;color:#c5ec96;font-size:13px">Ⅱ &nbsp; PAUSE</div>
      <h1 style="font-size:34px;letter-spacing:-1px;line-height:1.1">What brought<br>you here?</h1>
      <p style="margin:0 0 36px;color:#d2dfd6">You can close this tab anytime.</p>
      <button style="border:0;border-radius:30px;padding:17px;background:#c5ec96;color:#102e29;font:600 17px system-ui"></button>
    </main>`;
    const button = panel.querySelector('button');
    gate.setAttribute('aria-label','Pause before using X');
    gate.oncancel = e => e.preventDefault();
    let until = 0, ready = 0;
    function tick() {
      const now = Date.now();
      if (now < until || !document.body) return;
      if (!gate.isConnected) document.body.append(gate);
      if (!gate.open) {
        ready = now + waitSeconds * 1000;
        gate.showModal();
      }
      document.querySelectorAll('video:not([paused])').forEach(v => { if (!v.paused) v.pause(); });
      const left = Math.ceil((ready-now)/1000);
      button.disabled = left > 0;
      button.style.opacity = left > 0 ? '.65' : '1';
      button.textContent = left > 0 ? 'Wait ' + left + ' seconds' : 'Continue for 2 minutes';
    }
    button.onclick = () => {
      if (Date.now() < ready) return;
      until = Date.now() + sessionSeconds*1000;
      gate.close();
    };
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) { until = 0; gate.close(); }
      else tick();
    });
    tick();
    setInterval(tick, 250);
  }
  start();
})();

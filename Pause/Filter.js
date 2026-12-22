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
  function glassDock() {
    const style = document.createElement('style');
    style.textContent = `
      [data-pdock], [data-pdock] [data-pclear] {
        background:transparent!important; border-color:transparent!important; box-shadow:none!important;
      }
      [data-pdock] {
        isolation:isolate; overflow:visible!important;
        translate:0 -9px; scale:.94 1;
        transition:scale .4s cubic-bezier(.2,.9,.3,1.18),translate .35s ease!important;
      }
      [data-pdock][data-small] { scale:.81 .92; translate:0 -5px }
      [data-pdock]::before,[data-pdock]::after {
        content:"";position:absolute;pointer-events:none;border-radius:999px;
      }
      [data-pdock]::before {
        inset:0;z-index:-2;background:linear-gradient(165deg,#ffffff12,transparent 60%),rgba(18,19,24,.73);
        -webkit-backdrop-filter:blur(22px) saturate(155%);backdrop-filter:blur(22px) saturate(155%);
        box-shadow:inset 0 0 0 1px #ffffff29,inset 0 1px 1px #ffffff26,0 5px 16px #0003;
      }
      [data-pdock]::after {
        top:4px;bottom:4px;left:var(--px,0px);width:var(--pw,0px);z-index:-1;
        background:#ffffff30;box-shadow:inset 0 1px 1px #ffffff26;
        transition:left .42s cubic-bezier(.2,.86,.27,1.13),width .32s ease;
      }
      [data-pdock] a:active {scale:.91}
      @media(prefers-color-scheme:light){
        [data-pdock]::before{background:#ffffffe0}
        [data-pdock]::after{background:#19192420}
      }
      @media(prefers-reduced-motion:reduce){
        [data-pdock],[data-pdock]::after{transition:none!important}
      }
    `;
    document.documentElement.append(style);
    let dock, tabs=[], y=scrollY, path='', pending=0;
    const reduced=matchMedia('(prefers-reduced-motion:reduce)');
    function select(a) {
      if(!dock || !a) return;
      const b=dock.getBoundingClientRect(), r=a.getBoundingClientRect();
      if(!b.width || !r.width) return;
      const w=dock.offsetWidth, width=Math.min(w/tabs.length-8,82);
      const center=(r.left+r.width/2-b.left)*w/b.width;
      dock.style.setProperty('--px',Math.max(4,Math.min(w-width-4,center-width/2))+'px');
      dock.style.setProperty('--pw',width+'px');
    }
    function current(){
      return tabs.find(a=>a.pathname===location.pathname) ||
        tabs.find(a=>a.pathname!=='/' && location.pathname.startsWith(a.pathname)) ||
        tabs.find(a=>a.matches('[aria-current=page]'));
    }
    function find(){
      if(dock?.isConnected && tabs.every(a=>a.isConnected)) return;
      if(dock) dock.removeAttribute('data-pdock');
      dock=null; tabs=[];
      for(const home of document.querySelectorAll(x ? 'a[href="/home"]' : 'a[href="/"]')){
        for(let n=home.parentElement;n && n!==document.body;n=n.parentElement){
          const b=n.getBoundingClientRect();
          if(b.height>110) break;
          if(b.width<innerWidth*.72 || b.height<38 || Math.abs(innerHeight-b.bottom)>38 ||
             !['fixed','sticky','absolute'].includes(getComputedStyle(n).position)) continue;
          const links=[...n.querySelectorAll('a[href]')].filter(a=>a.offsetWidth && !/^\/reels?\b/.test(a.pathname));
          if(links.length<3 || links.length>7 || !links.some(a=>x ? /^\/(notifications|messages|explore|i\/chat)\b/.test(a.pathname) : /^\/(direct|explore)\//.test(a.pathname))) continue;
          dock=n; tabs=links;
          n.setAttribute('data-pdock','');
          for(const a of links) {
            for(let t=a.parentElement;t && t!==n;t=t.parentElement){
              t.setAttribute('data-pclear','');
              if(!t.querySelector('a[href="/"]') && t.querySelectorAll('a').length===1) break;
            }
          }
          n.querySelectorAll('div').forEach(d=>{if(d.offsetWidth>n.offsetWidth*.7)d.setAttribute('data-pclear','')});
          select(current()); return;
        }
      }
    }
    document.addEventListener('click',e=>{
      const a=e.target.closest?.('a');
      if(!tabs.includes(a)) return;
      select(a); pending=performance.now()+850;
    },true);
    document.addEventListener('scroll',()=>{
      if(!dock || reduced.matches) return;
      if(Math.abs(scrollY-y)>12 || scrollY<5){
        dock.toggleAttribute('data-small',scrollY>50 && scrollY>y);
        y=scrollY;
      }
    },{passive:true});
    function sync(){
      if(x && !document.documentElement.hasAttribute('data-x-session')){
        if(dock) dock.removeAttribute('data-pdock');
        dock=null; tabs=[]; return;
      }
      find();
      const now=performance.now();
      if(path!==location.pathname){
        if(path && pending>now && !reduced.matches){
          document.querySelector('main')?.animate([{opacity:.75,translate:'0 5px'},{opacity:1,translate:'0 0'}],
            {duration:220,easing:'ease-out'});
        }
        path=location.pathname; pending=0;
        dock?.removeAttribute('data-small');
        if(!current()) dock?.style.setProperty('--pw','0px');
        select(current());
      } else if(now>pending && pending){pending=0;select(current())}
    }
    addEventListener('resize',()=>select(current()));
    setInterval(sync,200); sync();
  }
  function start() {
    if (!document.documentElement) return setTimeout(start, 20);
    if (!x) {
      const css = document.createElement('style');
      css.textContent = (ig ? `
        a[href^="/reels/"],a[href="/reels"],
        [data-pause-explore] a:is([href="/explore"],[href="/explore/"],[href^="/explore/?"]),
        [data-pause-feed-hidden],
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
      if (ig) {
        glassDock();
        const marker = 'data-pause-feed-hidden';
        const labels = /^(sponsored|advertisement|ad|suggested for you|suggested post[s]?|recommended for you|because you follow .+|watch reel|view reel|reel[s]?)$/i;
        function filterFeed() {
          const path = location.pathname;
          if (document.documentElement.hasAttribute('data-pause-explore') && /^\/explore\/?$/.test(path)) {
            location.replace('/'); return;
          }
          const feed = /^\/(?:following\/?|favorites\/?)?$/.test(path);
          if (!feed) {
            document.querySelectorAll('[data-pause-feed-hidden]').forEach(n=>n.removeAttribute(marker));
            return;
          }
          for (const post of document.querySelectorAll('article,[role="article"]')) {
            if (post.closest('[role="dialog"],aside,[aria-label="Stories" i]')) continue;
            const reel = post.querySelector('a[href^="/reel/"],a[href^="/reels/"],a[href^="https://www.instagram.com/reel/"],[aria-label="Watch reel" i],[aria-label="Reels" i],[aria-label="Reel" i]');
            const header = post.querySelector('header,[role="banner"]');
            const tagged = [...(header || post).querySelectorAll('span,[aria-label],[role="heading"],button')].some(el=>{
              if(el.closest('a[href^="/p/"],[role="comment"],footer,figcaption')) return false;
              if(!header && el.closest('div[role="button"]') && el.textContent.length>80) return false;
              if(labels.test(el.getAttribute('aria-label') || '')) return true;
              if(!header && post.querySelector('img:not([alt*="profile picture" i]),video')?.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING) return false;
              return labels.test(el.textContent.trim().replace(/\s+/g,' '));
            });
            const hide = !!reel || tagged;
            if(hide && !post.hasAttribute(marker)) post.querySelectorAll('video').forEach(v=>v.pause());
            post.toggleAttribute(marker,hide);
          }
        }
        filterFeed();
        setInterval(filterFeed,400);
      }
      check();
      setInterval(check, 350);
      return;
    }
    glassDock();
    const clock = document.createElement('aside');
    clock.id = 'pause-x-clock';
    clock.setAttribute('role','timer');
    const css = document.createElement('style');
    css.textContent = `
      #pause-x-clock {
        position:fixed;top:8px;right:10px;z-index:999;pointer-events:none;
        display:flex;align-items:center;gap:8px;padding:7px 11px;border-radius:24px;
        color:white;font:600 13px system-ui;font-variant-numeric:tabular-nums;
        background:linear-gradient(150deg,#ffffff20,transparent),#101219b8;
        -webkit-backdrop-filter:blur(18px) saturate(160%);backdrop-filter:blur(18px) saturate(160%);
        box-shadow:inset 0 1px 2px #ffffff40,inset 0 0 0 1px #ffffff18,0 3px 10px #0002;
      }
      #pause-x-clock::before {content:"";width:3px;height:13px;border-radius:3px;
        background:#59e3bd;box-shadow:5px 0 #59e3bd;margin-right:5px}
      #pause-x-clock[data-low]::before{background:#ffb567;box-shadow:5px 0 #ffb567}
      #pause-x-clock[hidden]{display:none}
      [data-x-session] :is(a[href="/compose/post"],a[href="/compose/tweet"],[data-testid="FloatingActionButton_Tweet_Button"]):not([data-pdock] *) {
        background:linear-gradient(145deg,#55d6ffc9,#087de7cf)!important;border-radius:999px!important;
        -webkit-backdrop-filter:blur(16px);backdrop-filter:blur(16px);
        box-shadow:inset 0 1px 3px #ffffff90,inset 0 0 0 1px #ffffff30,0 5px 16px #00184244!important;
      }
      [data-x-session] [data-pdock]::before {background:linear-gradient(145deg,#ffffff16,transparent),#12151bb0}
      [data-x-session] [data-pdock] a {color:white!important}
      [data-x-session] [data-pdock] a svg {fill:currentColor!important}
    `;
    document.documentElement.append(css);
    function displayTime(seconds) {
      document.documentElement.toggleAttribute('data-x-session',seconds>0);
      clock.hidden = seconds<=0 || !!document.querySelector('[role="dialog"],[aria-modal="true"]') ||
        !['/home','/','/notifications','/notifications/mentions'].includes(location.pathname);
      if(clock.hidden) return;
      if(!clock.isConnected) document.body.append(clock);
      const label = Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0');
      if(clock.textContent!==label) clock.textContent=label;
      clock.toggleAttribute('data-low',seconds<=15);
      const underneath = document.elementFromPoint(innerWidth-38,23);
      clock.style.right = underneath?.closest('a,button,[role="button"]') ? '58px' : '10px';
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
      if (!document.body || document.hidden) return;
      const signingIn = /^\/(?:i\/flow\/|login\b|account\/|oauth\/|sessions\b|challenge\b)/i.test(location.pathname)
        || document.querySelector('input[type="password"],input[autocomplete="one-time-code"],input[autocomplete="username"],[data-testid="loginButton"],[data-testid="ocfEnterTextTextInput"]');
      displayTime(signingIn ? 0 : Math.max(0,Math.ceil((until-now)/1000)));
      if (signingIn) {
        if (gate.open) gate.close();
        until = 0;
        return;
      }
      if (now < until) return;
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
      if (document.hidden) { until = 0; displayTime(0); gate.close(); }
      else tick();
    });
    tick();
    setInterval(tick, 250);
  }
  start();
})();

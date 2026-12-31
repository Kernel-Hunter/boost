/* Boost website. Everything here is a demo of the app with sample figures:
   nothing is measured, stored or sent. */
(() => {
  "use strict";
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const root = document.documentElement;

  const press = (buttons, on) => buttons.forEach((b) => b.setAttribute("aria-pressed", String(b === on)));
  const gb = (n) => `${n.toFixed(2)} GB`;

  /* Counts from one number to another. A new call takes over from the last. */
  const running = new WeakMap();
  function count(el, to, show, ms = 700) {
    const from = running.get(el)?.now ?? Number(el.dataset.now ?? to);
    const run = { now: from };
    running.set(el, run);
    el.dataset.now = to;
    if (still) { run.now = to; el.textContent = show(to); return; }
    const t0 = performance.now();
    requestAnimationFrame(function step(t) {
      if (running.get(el) !== run) return;
      const k = Math.min(1, Math.max(0, (t - t0) / ms));
      run.now = from + (to - from) * (1 - (1 - k) ** 3);
      el.textContent = show(run.now);
      if (k < 1) requestAnimationFrame(step);
    });
  }

  function whenSeen(el, run, threshold = 0.25) {
    if (!el) return;
    if (still || !("IntersectionObserver" in window)) { run(); return; }
    const io = new IntersectionObserver((es) => {
      if (es.some((e) => e.isIntersecting)) { io.disconnect(); run(); }
    }, { threshold });
    io.observe(el);
  }

  $$(".reveal").forEach((el) => whenSeen(el, () => el.classList.add("in"), 0.08));

  /* ---------------------------------------------------- menu on small screens */
  const menuBtn = $(".menu-btn"), nav = $("#nav");
  if (menuBtn && nav) {
    const open = (yes) => { nav.classList.toggle("open", yes); menuBtn.setAttribute("aria-expanded", String(yes)); };
    menuBtn.addEventListener("click", () => open(!nav.classList.contains("open")));
    nav.addEventListener("click", (e) => { if (e.target.closest("a")) open(false); });
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && nav.classList.contains("open")) { open(false); menuBtn.focus(); }
    });
    document.addEventListener("click", (e) => { if (!e.target.closest(".menubar")) open(false); });
  }

  /* ---------------------------------------------------- copy */
  async function copyText(text) {
    try { await navigator.clipboard.writeText(text); return true; } catch {
      const box = document.createElement("textarea");
      box.value = text;
      box.style.cssText = "position:fixed;opacity:0";
      document.body.append(box);
      box.select();
      const ok = document.execCommand("copy");
      box.remove();
      return ok;
    }
  }
  const said = document.createElement("p");
  said.className = "sr";
  said.setAttribute("role", "status");
  document.body.append(said);
  $$("[data-copy]").forEach((btn) => {
    let timer;
    btn.addEventListener("click", async () => {
      const ok = await copyText(btn.dataset.copy);
      const label = $("[data-label]", btn), use = $("use", btn);
      if (label) label.textContent = ok ? "Copied" : "Select it";
      if (ok) use.setAttribute("href", "#i-check");
      said.textContent = ok ? "Copied" : "Your browser did not allow copying. Select the text instead.";
      clearTimeout(timer);
      timer = setTimeout(() => {
        if (label) label.textContent = "Copy";
        use.setAttribute("href", "#i-copy");
        said.textContent = "";
      }, 1800);
    });
  });

  /* ---------------------------------------------------- install */
  // One click downloads the newest Boost for this computer and shows what to do next.
  const os = root.dataset.os, card = $(`.ways > [data-for="${os}"]`), section = $("#install");
  const started = (li) => { $(".started", li).textContent = "Your download has started. When it is done:"; };
  if (card) card.parentElement.prepend(card);
  $$("[data-install]").forEach((a) => {
    a.setAttribute("href", card ? $("[data-get]", card).href : "#install");
    if (a.hasAttribute("data-long")) a.textContent = os === "windows" ? "Download for Windows" : os === "mac" ? "Download for Mac" : "How to install";
    a.addEventListener("click", () => {
      if (!card) return;
      started(card);
      section.scrollIntoView({ behavior: still ? "auto" : "smooth" });
    });
  });
  $$("[data-get]").forEach((a) => a.addEventListener("click", () => started(a.closest("li"))));

  // The feed that installed copies read, on this same site, names the newest Windows version.
  if (section) fetch("windows-update.txt", { cache: "no-cache" }).then((r) => (r.ok ? r.text() : "")).then((feed) => {
    const found = feed.match(/^url=(https:\/\/github\.com\/Kernel-Hunter\/boost\/releases\/download\/(?:windows-)?v[\d.]+\/Boost\.exe)\s*$/m);
    if (!found) return;
    $('[data-get="windows"]').href = found[1];
    if (os === "windows") $$("[data-install]").forEach((a) => { a.href = found[1]; });
  }).catch(() => {});

  /* ---------------------------------------------------- themes */
  const finishButtons = $$("[data-set-finish]");
  const finishNotes = { glass: "Frosted glass over folds of silk.", matte: "Solid surfaces and quieter colors, with no glass and no glow." };
  finishButtons.forEach((btn) => btn.addEventListener("click", () => {
    const name = btn.dataset.setFinish;
    document.getElementById("themeShot").classList.toggle("matte", name === "matte");
    document.getElementById("finishNote").textContent = finishNotes[name];
    finishButtons.forEach((b) => b.setAttribute("aria-pressed", String(b === btn)));
  }));

  const themeButtons = $$("[data-set-theme]");
  themeButtons.forEach((btn) => btn.addEventListener("click", () => {
    const name = btn.dataset.setTheme;
    if (name === "silk") delete root.dataset.theme; else root.dataset.theme = name;
    themeButtons.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setTheme === name)));
    $('meta[name="theme-color"]').content = getComputedStyle(root).getPropertyValue("--base").trim();
  }));

  /* ---------------------------------------------------- menu bar panel */
  // Left Running, in the hero.
  const left = $("#left");
  if (left) {
    const rows = $$(".left-list li", left);
    const total = rows.reduce((sum, li) => sum + Number(li.dataset.mb), 0);
    const size = (mb) => (mb >= 1024 ? `${(mb / 1024).toFixed(2)} GB` : `${mb} MB`);
    const say = () => {
      const on = rows.filter((li) => !li.classList.contains("is-gone"));
      const held = on.reduce((sum, li) => sum + Number(li.dataset.mb), 0);
      $("#leftSum").textContent = size(held);
      $("#leftText").textContent = on.length ? `held by ${on.length} program${on.length === 1 ? "" : "s"} left behind` : "nothing left behind";
      $("#leftResult").textContent = `${size(total - held)} is free again. Nothing on your Mac was touched.`;
    };
    rows.forEach((li) => {
      const button = $(".left-quit", li);
      button.addEventListener("click", () => {
        li.classList.add("is-gone");
        button.disabled = true;
        button.textContent = "Done";
        say();
        const next = $(".left-quit:not(:disabled)", left);
        if (next) next.focus({ preventScroll: true });
      });
    });
  }

  const pop = $("#pop");
  if (pop) {
    const kinds = ["App", "Wired", "Compressed", "Cached", "Free", "Other"];
    const states = [
      { pct: 84, used: 13.4, split: [7.2, 2.3, 3.9, 1.6, 0.3, 0.7], apps: ["3.40 GB", "2.60 GB", "1.30 GB", "492 MB"], text: "Getting busy" },
      { pct: 76, used: 12.3, split: [6.5, 2.3, 3.5, 1.5, 1.5, 0.7], apps: ["2.90 GB", "2.30 GB", "1.00 GB", "492 MB"], text: "Running normally" }
    ];
    const btn = $("#freeBtn"), label = $("span", btn), result = $("#popResult");
    let step = 0;
    const show = (s) => {
      $("#gaugeVal").style.strokeDashoffset = String(100 - s.pct);
      count($("#gaugePct"), s.pct, (v) => `${Math.round(v)}%`, 900);
      count($("#popUsed"), s.used, (v) => v.toFixed(2), 900);
      $$("#popSplit i").forEach((el, i) => el.style.setProperty("--n", s.split[i]));
      $$("#popKey b").forEach((el, i) => { el.textContent = s.split[i] < 1 ? `${Math.round(s.split[i] * 1024)} MB` : gb(s.split[i]); });
      $$("#popApps b").forEach((el, i) => { el.textContent = s.apps[i]; });
      $("#popStatus").textContent = s.text;
      pop.classList.toggle("is-easy", s === states[1]);
    };
    show(states[0]);
    btn.addEventListener("click", () => {
      if (btn.getAttribute("aria-disabled") === "true") return;
      if (step === 2) {
        step = 0;
        show(states[0]);
        label.textContent = "Free Memory";
        result.textContent = "Try it. Nothing on your Mac is touched.";
        return;
      }
      btn.setAttribute("aria-disabled", "true");
      label.textContent = "Asking macOS…";
      setTimeout(() => {
        step += 1;
        if (step === 1) {
          show(states[1]);
          result.innerHTML = "<b>1.10 GB came back.</b> Swap did not grow, and none of your apps closed.";
          label.textContent = "Free Memory";
        } else {
          result.innerHTML = "<b>Nothing more was idle,</b> and Boost says so.";
          label.textContent = "Start over";
        }
        btn.removeAttribute("aria-disabled");
      }, still ? 0 : 800);
    });
  }

  /* ---------------------------------------------------- film */
  const film = $("#film"), filmPlay = $("#filmPlay");
  if (film && filmPlay) {
    film.controls = false;
    filmPlay.hidden = false;
    filmPlay.addEventListener("click", () => {
      filmPlay.hidden = true;
      film.controls = true;
      film.focus();
      film.play();
    });
  }

  /* ---------------------------------------------------- why slow */
  const causes = {
    memory: ["Memory is getting tight", "Safari holds 3.40 GB of your 16.00 GB, more than anything else.", { memory: ["13.4 GB"], cpu: ["46%", "71 °C"], gpu: ["38%", "62 °C"] }],
    cpu: ["Xcode is using 6 of 8 cores", "Fine if you asked it to do something. If not, pause it and see what gets faster.", { cpu: ["81%", "78 °C"] }],
    heat: ["Your Mac is hot, so it is slowing itself down", "Xcode is working the hardest, at 74% of the processor.", { cpu: ["88%", "101 °C"], gpu: ["41%", "88 °C"] }, "cpu"],
    disk: ["Your disk is almost full", "8 GB left. macOS needs free space to swap memory and to update.", { disk: ["8 GB"] }],
    strays: ["3 leftover processes hold 1.03 GB", "Developer tools still running after what started them closed.", { strays: ["3", "holding 1.03 GB"] }],
    none: ["Nothing is slowing your Mac down", "So there is nothing to click.", {}]
  };
  const calm = { memory: ["9.6 GB", "of 16 GB"], cpu: ["12%", "48 °C"], gpu: ["9%", "44 °C"], strays: ["0", "nothing left behind"], disk: ["312 GB", "of 994 GB"] };
  const causeButtons = $$("[data-cause]");
  function tell(key) {
    const [title, text, changed, culprit = key] = causes[key];
    $("#verdictTitle").textContent = title;
    $("#verdictText").textContent = text;
    $(".verdict").classList.toggle("ok", key === "none");
    $$("[data-read]").forEach((card) => {
      const id = card.dataset.read, now = changed[id] ?? [];
      $("b", card).textContent = now[0] ?? calm[id][0];
      $("span", card).textContent = now[1] ?? calm[id][1];
      card.classList.toggle("is-cause", id === culprit);
      card.classList.toggle("white", id === "memory" && id !== culprit);
    });
  }
  causeButtons.forEach((b) => b.addEventListener("click", () => { press(causeButtons, b); tell(b.dataset.cause); }));
  if (causeButtons.length) tell("memory");

  /* ---------------------------------------------------- disk map */
  /* Squarified treemap: fills a box with tiles as close to square as it can. */
  function squarify(values, W, H) {
    const total = values.reduce((a, b) => a + b, 0), out = [];
    const areas = values.map((v) => (v / total) * W * H);
    let x = 0, y = 0, w = W, h = H, i = 0;
    while (i < areas.length) {
      const side = Math.min(w, h);
      let row = [], sum = 0, worst = Infinity;
      while (i < areas.length) {
        const next = [...row, areas[i]], s = sum + areas[i];
        const bad = Math.max((side * side * Math.max(...next)) / (s * s), (s * s) / (side * side * Math.min(...next)));
        if (bad > worst) break;
        row = next; sum = s; worst = bad; i += 1;
      }
      const deep = sum / side;
      let at = 0;
      for (const a of row) {
        const long = a / deep;
        out.push(w >= h ? [x, y + at, deep, long] : [x + at, y, long, deep]);
        at += long;
      }
      if (w >= h) { x += deep; w -= deep; } else { y += deep; h -= deep; }
    }
    return out;
  }

  const map = $("#map");
  if (map) {
    const groups = $$(".tiles", map), note = $("#mapNote"), firstNote = note.textContent;
    const safeBtn = $("#mapSafe"), removeBtn = $("#mapRemove");
    const FREE = 312;
    let free = FREE, done = false;
    const value = (t) => Number(t.dataset.gb);
    const box = (t) => $("input", t);

    const pen = document.createElement("canvas").getContext("2d");
    pen.font = "600 14px Archivo, sans-serif";
    const wide = (word) => pen.measureText(word).width;

    function lay(list) {
      const W = list.clientWidth, H = list.clientHeight;
      const tiles = $$(".tile:not([hidden])", list).sort((a, b) => value(b) - value(a));
      if (!tiles.length || !W) return;
      const total = tiles.reduce((s, t) => s + value(t), 0);
      /* The smallest tiles are drawn a little bigger so a finger can hit them. */
      let rects, floor = 0;
      do {
        rects = squarify(tiles.map((t) => Math.max(value(t), floor * total)), W, H);
        floor += 0.004;
      } while (floor < 0.12 && rects.some((r) => Math.min(r[2], r[3]) < 30));
      tiles.forEach((t, i) => {
        const [x, y, w, h] = rects[i];
        Object.assign(t.style, { left: `${x}px`, top: `${y}px`, width: `${w}px`, height: `${h}px` });
        /* A name is shown only where it fits without breaking a word. */
        const words = $(".t-name", t)?.textContent.split(/\s|(?<=-)/) ?? [""], room = w - 26;
        const widest = Math.max(...words.map(wide)), lines = Math.ceil((words.reduce((s, x) => s + wide(x) + 4, 0) / room) * 1.15);
        const full = h >= 40 + Math.max(1, lines) * 18, line = lines <= 1 && h >= 34;
        t.classList.toggle("tiny", t.matches(".freed") ? w < 110 || h < 70 : widest > room || !(full || line));
        t.classList.toggle("short", !full && line);
      });
    }
    const total = (list, gone) => {
      const all = $$(".tile:not(.freed)", list).reduce((s, t) => s + value(t), 0);
      $("h3 span", list.parentElement).textContent = gb(all - gone);
    };
    const layAll = () => groups.forEach(lay);
    const chosen = () => $$(".tile:not([hidden])", map).filter((t) => box(t)?.checked);

    function update() {
      const on = chosen(), sum = on.reduce((s, t) => s + value(t), 0);
      $$(".tile", map).forEach((t) => t.classList.toggle("on", Boolean(box(t)?.checked)));
      map.classList.toggle("choosing", on.length > 0);
      $("#mapChosenCard").classList.toggle("on", on.length > 0);
      $("#mapCount").textContent = on.length ? `${on.length} chosen` : "Nothing chosen";
      count($("#mapChosen"), sum, (v) => (v < 0.005 ? "0 GB" : gb(v)), 450);
      removeBtn.disabled = !on.length && !done;
      if (!done) removeBtn.textContent = "Remove";
      safeBtn.textContent = on.length ? "Choose None" : "Choose Safe";
    }

    const tell = (t) => {
      if (!t?.dataset.note) return;
      note.innerHTML = "<b></b> ";
      note.firstChild.textContent = `${$(".t-name", t).textContent}, ${$(".t-size", t).textContent}.`;
      note.append(t.dataset.note);
    };
    map.addEventListener("pointerover", (e) => { if (e.pointerType === "mouse") tell(e.target.closest(".tile")); });
    map.addEventListener("focusin", (e) => tell(e.target.closest(".tile")));
    map.addEventListener("change", update);

    safeBtn.addEventListener("click", () => {
      const clear = chosen().length > 0;
      $$(".tile", map).forEach((t) => { if (box(t)) box(t).checked = !clear && !t.hidden && t.hasAttribute("data-safe"); });
      note.textContent = clear ? firstNote : "Only caches that their own tools make again. Models, files, apps and projects are never part of Safe.";
      update();
    });

    removeBtn.addEventListener("click", () => {
      if (done) {
        done = false;
        $$(".freed", map).forEach((t) => t.remove());
        groups.forEach((list) => total(list, 0));
        $$(".tile", map).forEach((t) => { t.hidden = false; t.classList.remove("going"); });
        free = FREE;
        count($("#mapFree"), free, gb);
        safeBtn.disabled = false;
        note.textContent = firstNote;
        update();
        layAll();
        return;
      }
      const gone = chosen(), sum = gone.reduce((s, t) => s + value(t), 0);
      const cache = gone.some((t) => t.closest(".g-caches")), other = gone.some((t) => !t.closest(".g-caches"));
      gone.forEach((t) => t.classList.add("going"));
      setTimeout(() => {
        groups.forEach((list) => {
          const mine = gone.filter((t) => list.contains(t));
          if (!mine.length) return;
          const back = mine.reduce((s, t) => s + value(t), 0);
          mine.forEach((t) => { t.hidden = true; box(t).checked = false; });
          const hole = document.createElement("li");
          hole.className = "tile freed";
          hole.dataset.gb = String(back);
          hole.innerHTML = `<div><b>${gb(back)}</b>${list.closest(".g-caches") ? "free again" : "in the Trash"}</div>`;
          list.append(hole);
          total(list, back);
          lay(list);
        });
        done = true;
        update();
        /* What went to the Trash still takes space until the Trash is emptied. */
        const now = gone.filter((t) => t.closest(".g-caches")).reduce((s, t) => s + value(t), 0);
        free = FREE + now;
        count($("#mapFree"), free, gb, 1100);
        removeBtn.textContent = "Start over";
        safeBtn.disabled = true;
        note.innerHTML = "<b></b> ";
        note.firstChild.textContent = `${gb(sum)} removed.`;
        note.append(cache && other ? "Caches are gone. The rest waits in the Trash, and frees its space when you empty it."
          : cache ? "The tools that own these caches make what they need again." : "It waits in the Trash, and frees its space when you empty it.");
      }, still ? 0 : 260);
    });

    layAll();
    update();
    document.fonts?.ready.then(layAll);
    new ResizeObserver(layAll).observe(map);
  }

  /* ---------------------------------------------------- cached memory */
  const kindsText = {
    app: "<b>App.</b> What your open apps are using right now.",
    wired: "<b>Wired.</b> macOS itself. It has to stay in memory, and nothing can shrink it.",
    squeezed: "<b>Squeezed.</b> Memory macOS packed smaller instead of writing it to disk. Reading it back is much faster than reading from an SSD.",
    cached: "<b>Cached.</b> Files kept in memory because nothing else needed the room. When an app asks, macOS hands it over. A big cache means spare memory is being put to use.",
    free: "<b>Free.</b> Memory nothing is using. macOS keeps this small on purpose.",
    other: "<b>Other.</b> The small remainder that fits none of the kinds above."
  };
  const bar = $("#bar");
  if (bar) {
    const parts = $$("button", bar), modes = $$("[data-count]");
    const show = (mode) => {
      const used = ["app", "wired", "squeezed"].concat(mode === "cleaner" ? "cached" : []);
      parts.forEach((p) => p.classList.toggle("counted", used.includes(p.dataset.key)));
      count($("#countNum"), mode === "cleaner" ? 13 : 9.6, (v) => `${v.toFixed(1)} GB`, 500);
      $("#countText").textContent = mode === "cleaner" ? "if you count cache as used" : "really in use, of 16 GB";
    };
    parts.forEach((p) => p.addEventListener("click", () => { press(parts, p); $("#anatomyDetail").innerHTML = kindsText[p.dataset.key]; }));
    modes.forEach((m) => m.addEventListener("click", () => { press(modes, m); show(m.dataset.count); }));
    $("#countNum").dataset.now = "9.6";
    show("boost");
  }

  /* ---------------------------------------------------- pause */
  const freeze = $("#freeze"), pauseBtn = $("#pauseBtn");
  if (freeze) {
    whenSeen(freeze, () => freeze.classList.add("seen"));
    pauseBtn.addEventListener("click", () => {
      const paused = freeze.classList.toggle("is-paused");
      $("span", pauseBtn).textContent = paused ? "Resume" : "Pause";
      $("use", pauseBtn).setAttribute("href", paused ? "#i-play" : "#i-pause");
      $("#freezeMeta").textContent = paused ? "Paused, 0% processor" : "1.2 GB, 6.4% processor";
      $("#freezeNote").textContent = paused ? "Figma is paused and uses no processor." : "Figma is running again.";
    });
  }

  /* ---------------------------------------------------- history */
  const day = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
  const ranges = {
    "2h": { v: [66, 68, 71, 74, 72, 69, 67, 65, 64, 62, 60, 59, 61, 63, 66, 68, 71, 74, 76, 73, 70, 68, 67, 65], x: ["2 hours ago", "now"], swap: 0, name: "2 hours", at: (i) => (i === 23 ? "now" : `${(23 - i) * 5} minutes ago`) },
    "24h": { v: [61, 58, 55, 53, 51, 50, 52, 58, 66, 72, 76, 74, 70, 77, 84, 88, 85, 79, 74, 71, 73, 69, 66, 62], x: ["midnight", "6:00", "12:00", "18:00", "now"], swap: 2, name: "24 hours", at: (i) => `yesterday at ${i}:00` },
    "7d": { v: [42, 48, 45, 52, 61, 55, 58, 92, 53, 58, 64, 59, 62, 68, 74, 71, 71, 78, 73, 69, 66, 72, 63, 58, 61, 57, 54, 52], x: day, swap: 4, name: "7 days", at: (i) => `${day[Math.floor(i / 4)]} at ${(i % 4) * 6}:00` }
  };
  const plot = $("#plot");
  if (plot) {
    const buttons = $$("[data-range]");
    let now;
    const draw = (key) => {
      now = ranges[key];
      const peak = Math.max(...now.v), mean = Math.round(now.v.reduce((a, b) => a + b, 0) / now.v.length);
      plot.innerHTML = now.v.map((v, i) => `<i style="--v:${v};--i:${i}"${v === peak ? ' class="peak"' : ""}></i>`).join("");
      $("#plotX").innerHTML = now.x.map((t) => `<span>${t}</span>`).join("");
      const swap = now.swap ? `Swap appeared ${now.swap} times.` : "No swap.";
      $("#trendSum").textContent = `Peak ${peak}%, average ${mean}%. ${swap}`;
      plot.setAttribute("aria-label", `Bar chart of memory use over the last ${now.name}. Peak ${peak} percent, ${now.at(now.v.indexOf(peak))}. Average ${mean} percent.`);
    };
    const grow = () => { plot.classList.add("low"); requestAnimationFrame(() => requestAnimationFrame(() => plot.classList.remove("low"))); };
    draw("24h");
    if (!still) { plot.classList.add("low"); whenSeen(plot, () => plot.classList.remove("low")); }
    buttons.forEach((b) => b.addEventListener("click", () => { press(buttons, b); draw(b.dataset.range); if (!still) grow(); }));
    plot.addEventListener("pointermove", (e) => {
      const r = plot.getBoundingClientRect();
      const i = Math.max(0, Math.min(now.v.length - 1, Math.floor(((e.clientX - r.left) / r.width) * now.v.length)));
      $("#trendTip").textContent = `${now.v[i]}% ${now.at(i)}`;
    });
  }

  /* ---------------------------------------------------- the app's screens */
  const tabs = $$('.shot-tabs [role="tab"]');
  const openTab = (tab, focus) => {
    tabs.forEach((t) => {
      const on = t === tab;
      t.setAttribute("aria-selected", String(on));
      t.tabIndex = on ? 0 : -1;
      document.getElementById(t.getAttribute("aria-controls")).hidden = !on;
    });
    if (focus) tab.focus();
    const tray = tab.parentElement;
    tray.scrollTo({ left: tab.offsetLeft - (tray.clientWidth - tab.offsetWidth) / 2, behavior: still ? "auto" : "smooth" });
  };
  tabs.forEach((tab, i) => {
    tab.addEventListener("click", () => openTab(tab));
    tab.addEventListener("keydown", (e) => {
      const to = { ArrowRight: i + 1, ArrowLeft: i - 1, Home: 0, End: tabs.length - 1 }[e.key];
      if (to === undefined) return;
      e.preventDefault();
      openTab(tabs[(to + tabs.length) % tabs.length], true);
    });
  });
})();

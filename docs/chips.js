// A working copy of the DeskChips column, with made-up meetings on a pretend office-hours clock.
(function () {
  const root = document.getElementById("demo");
  if (!root) return;

  const PER_PAGE = 6;
  const MIN = 60e3;
  const atDay = (days, h, m) => {
    const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() + days); d.setHours(h, m);
    return d;
  };
  // The demo runs on a pretend clock that starts at 12:22 today, so its meetings
  // fall in office hours (10 am to 7 pm) whatever time it is for the visitor.
  const loaded = Date.now();
  const demoStart = +atDay(0, 12, 22);
  const clock = () => demoStart + (Date.now() - loaded);
  const meetings = [
    { title: "Tiru catch-up", start: atDay(0, 13, 0), mins: 30, color: "#e5484d", cal: "Work" },
    { title: "Srihari & Rishitha lunch", start: atDay(0, 13, 30), mins: 60, color: "#30a46c", cal: "Personal" },
    { title: "Teja review", start: atDay(0, 15, 0), mins: 60, color: "#0673f9", cal: "Work" },
    { title: "Kishore & Swathi sync", start: atDay(0, 17, 30), mins: 30, color: "#0673f9", cal: "Work" },
    { title: "Mahendra sync", start: atDay(1, 10, 0), mins: 15, color: "#0673f9", cal: "Work" },
    { title: "Prassu design meeting", start: atDay(1, 11, 30), mins: 60, color: "#0673f9", cal: "Work" },
    { title: "Prasad & Ratnasri review", start: atDay(1, 14, 0), mins: 60, color: "#0673f9", cal: "Work" },
    { title: "Kishore's farewell", start: atDay(3, 17, 0), mins: 90, color: "#8e4ec6", cal: "Personal" },
    { title: "Prahlad trip", start: atDay(5, 10, 0), mins: 120, color: "#f76b15", cal: "Travel" },
  ].sort((a, b) => a.start - b.start);

  const pad = (n) => String(n).padStart(2, "0");
  const countdown = (ms) => {
    const mins = Math.floor(ms / MIN), d = Math.floor(mins / 1440), h = Math.floor((mins % 1440) / 60), m = mins % 60;
    if (d > 0) return `${d}d ${pad(h)}h`;
    if (h > 0) return `${h}h ${pad(m)}m`;
    return `${Math.max(m, 1)}m`;
  };
  const time = (d) => d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
  const dayStart = (d) => { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; };
  const dayName = (d) => {
    const diff = Math.round((dayStart(d) - dayStart(new Date())) / 864e5);
    if (diff === 0) return "Today";
    if (diff === 1) return "Tomorrow";
    return d.toLocaleDateString([], { weekday: "short", day: "numeric" });
  };
  const longDay = (d) => d.toLocaleDateString([], { weekday: "short", day: "numeric", month: "short" });
  const booked = (list) => {
    const mins = list.reduce((s, m) => s + m.mins, 0), h = Math.floor(mins / 60), m = mins % 60;
    return h ? `${h}h${m ? ` ${pad(m)}m` : ""}` : `${m}m`;
  };
  const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);

  // Same paging as the app: a date chip heads each day and repeats at the top of a page a day runs onto.
  function pages() {
    const groups = [];
    for (const m of meetings) {
      const key = +dayStart(m.start);
      let g = groups.find((x) => x.key === key);
      if (!g) groups.push((g = { key, day: m.start, items: [] }));
      g.items.push(m);
    }
    const out = []; let page = [];
    for (const g of groups) {
      g.items.forEach((m, i) => {
        if (i === 0 && page.length + 2 > PER_PAGE) { out.push(page); page = []; }
        if (i === 0 || page.length === 0) page.push({ day: g });
        page.push({ meeting: m });
        if (page.length >= PER_PAGE) { out.push(page); page = []; }
      });
    }
    if (page.length) out.push(page);
    return out;
  }

  let current = 0;
  function render() {
    const now = clock();
    const all = pages();
    current = Math.min(current, all.length - 1);
    const html = all[current].map((c) => {
      if (c.day) {
        const g = c.day, n = g.items.length;
        const next = g.items.find((m) => m.start > now);
        const rows = g.items.map((m) => `<li><time>${time(m.start)}</time><i style="background:${m.color}"></i><span>${esc(m.title)}</span></li>`).join("");
        return `<div class="card daycard" tabindex="0" aria-label="${dayName(g.day)}: ${n} ${n === 1 ? "meeting" : "meetings"}">
          <div class="stamp day"><b>${dayName(g.day).toUpperCase()}</b><small>${n} ${n === 1 ? "meeting" : "meetings"}</small></div>
          <div class="summary" role="tooltip">
            <span class="pill">${dayName(g.day)} · ${longDay(g.day)}</span>
            <h3>${n} ${n === 1 ? "meeting" : "meetings"} · ${booked(g.items)} booked</h3>
            <p>From ${time(g.items[0].start)} to ${time(new Date(+g.items[n - 1].start + g.items[n - 1].mins * MIN))}${next ? ` · next in ${countdown(next.start - now)}` : ""}</p>
            <ul>${rows}</ul>
          </div></div>`;
      }
      const m = c.meeting, ms = m.start - now;
      const soon = ms > 0 && ms <= 60 * MIN;
      const label = ms <= 0 ? "NOW" : countdown(ms);
      const end = new Date(+m.start + m.mins * MIN);
      return `<div class="card event" tabindex="0" aria-label="${esc(m.title)}, ${ms <= 0 ? "happening now" : "starts in " + label}">
        <div class="stamp${soon ? " soon" : ""}"><b>${label}</b><small>${esc(m.title)}</small></div>
        <div class="info"><strong>${esc(m.title)}</strong><span>${time(m.start)}${m.mins ? ` – ${time(end)}` : ""}</span><span>${dayName(m.start)} · ${m.cal}</span></div>
        <i class="dot" style="background:${m.color}"></i></div>`;
    }).join("");
    const up = `<button class="arrow" type="button" aria-label="Earlier chips" ${current === 0 ? "disabled" : ""} data-go="-1">${chevron("up")}</button>`;
    const down = `<button class="arrow" type="button" aria-label="Later chips" ${current === all.length - 1 ? "disabled" : ""} data-go="1">${chevron("down")}</button>`;
    const focused = document.activeElement && root.contains(document.activeElement) ? document.activeElement.getAttribute("aria-label") : null;
    root.innerHTML = up + html + down;
    if (focused) root.querySelector(`[aria-label="${CSS.escape(focused)}"]`)?.focus();
  }
  function chevron(dir) {
    const d = dir === "up" ? "M3 9.5 8 4.5l5 5" : "M3 6.5l5 5 5-5";
    return `<svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="${d}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  }
  root.addEventListener("click", (e) => {
    const b = e.target.closest("button[data-go]");
    if (!b || b.disabled) return;
    current += Number(b.dataset.go);
    render();
  });
  render();
  setInterval(render, 30e3);
})();

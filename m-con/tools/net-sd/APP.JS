// m-con net-monitor page script. Polls /status.json, renders, and plots today's CSV. generated_by: claude-fable-5-1 (D-61)
(function () {
  var $ = function (id) { return document.getElementById(id); };
  function td(t, cls) { var c = document.createElement('td'); c.textContent = t; if (cls) c.className = cls; return c; }
  function row(tb, cells) { var r = document.createElement('tr'); cells.forEach(function (c) { r.appendChild(c); }); tb.appendChild(r); }
  function age(s) { return s < 90 ? s + ' s' : s < 5400 ? Math.round(s / 60) + ' min' : s < 172800 ? (s / 3600).toFixed(1) + ' h' : Math.round(s / 86400) + ' d'; }
  function card(label, value, cls) { var d = document.createElement('div'); d.className = 'card'; var b = document.createElement('b'); b.textContent = value; if (cls) b.className = cls; var s = document.createElement('span'); s.textContent = label; d.appendChild(b); d.appendChild(s); return d; }
  function flags(f) { var n = []; if (f & 1) n.push('ARP'); if (f & 2) n.push('DHCP'); if (f & 4) n.push('DHCP server'); if (f & 8) n.push('mDNS'); return n.join(', '); }

  function render(s) {
    $('alarm').textContent = s.alarm ? '  ALARM' : ''; $('alarm').className = s.alarm ? 'bad' : '';
    var cards = $('cards'); cards.textContent = '';
    cards.appendChild(card('uptime', age(s.uptime_s)));
    cards.appendChild(card('time (UTC)', s.time || 'not set', s.time ? '' : 'warn'));
    cards.appendChild(card('address', s.ip + (s.dhcp ? ' (DHCP)' : '')));
    cards.appendChild(card('free RAM', s.free_ram + ' B', s.free_ram < 300 ? 'warn' : ''));
    cards.appendChild(card('Vcc', (s.vcc_mv / 1000).toFixed(2) + ' V'));
    cards.appendChild(card('chip temp', s.temp_c + ' °C (uncalibrated)'));
    cards.appendChild(card('last reset', s.reset));
    cards.appendChild(card('SD card', s.sd ? 'mounted' : 'none', s.sd ? 'ok' : 'warn'));
    cards.appendChild(card('nexus link', s.nexus ? (s.rtc ? 'RTC ' + s.rtc : 'ok') : 'down', s.nexus ? 'ok' : 'warn'));
    cards.appendChild(card('frames seen', s.inv_frames + ' (' + s.inv_arp + ' ARP, ' + s.inv_dhcp + ' DHCP, ' + s.inv_mdns + ' mDNS)'));
    cards.appendChild(card('requests', s.requests));

    var tb = $('hb').tBodies[0]; tb.textContent = '';
    if (!s.heartbeats.length) row(tb, [td('no heartbeats yet: run tools/mcon-heartbeat.sh on each host')]);
    s.heartbeats.forEach(function (h) { row(tb, [td(h.host), td(age(h.age_s)), td(h.down ? 'DOWN' : 'up', h.down ? 'bad' : 'ok'), td(h.line)]); });
    tb = $('pr').tBodies[0]; tb.textContent = '';
    if (!s.probes.length) row(tb, [td('no probes configured (CONFIG.TXT probe=...)')]);
    s.probes.forEach(function (p) { row(tb, [td(p.name), td(p.ip + ':' + p.port), td(p.ok ? 'up' : (p.fails >= 2 ? 'DOWN' : 'failing'), p.ok ? 'ok' : (p.fails >= 2 ? 'bad' : 'warn')), td(p.ok ? p.rtt_ms + ' ms' : ''), td(p.fails)]); });
    tb = $('inv').tBodies[0]; tb.textContent = '';
    if (!s.inv_active) row(tb, [td('inventory off (socket 0 not in MACRAW mode)')]);
    s.hosts.sort(function (a, b) { return a.last_min - b.last_min; }).forEach(function (h) { row(tb, [td(h.mac), td(h.ip === '0.0.0.0' ? '' : h.ip), td(h.name), td(flags(h.flags)), td(age(h.first_min * 60) + ' ago'), td(age(h.last_min * 60) + ' ago')]); });
  }

  function plot(csv) {
    var lines = csv.trim().split('\n'); if (lines.length < 2) return;
    var head = lines[0].split(','), ci = head.indexOf('free_ram'), ti = head.indexOf('temp_c'), hi = head.indexOf('hb_down'), pi = head.indexOf('probe_down');
    var rows = lines.slice(1).map(function (l) { return l.split(','); });
    var c = $('chart'), g = c.getContext('2d'), W = c.width, H = c.height, pad = 30;
    var fg = getComputedStyle(document.body).color;
    g.clearRect(0, 0, W, H); g.font = '12px system-ui'; g.fillStyle = fg; g.strokeStyle = fg; g.lineWidth = 1;
    function series(idx, color, lo, hi, label, y0) {
      g.strokeStyle = color; g.beginPath();
      rows.forEach(function (r, i) { var v = +r[idx]; var x = pad + (W - 2 * pad) * i / Math.max(1, rows.length - 1); var y = H - pad - (H - 2 * pad) * (v - lo) / (hi - lo); i ? g.lineTo(x, y) : g.moveTo(x, y); });
      g.stroke(); g.fillStyle = color; g.fillText(label, pad, y0);
    }
    var ram = rows.map(function (r) { return +r[ci]; }), rmin = Math.min.apply(null, ram), rmax = Math.max.apply(null, ram);
    series(ci, '#3b7dd8', rmin - 10, rmax + 10, 'free RAM ' + rmin + '-' + rmax + ' B', 14);
    var tmp = rows.map(function (r) { return +r[ti]; }), tmin = Math.min.apply(null, tmp), tmax = Math.max.apply(null, tmp);
    series(ti, '#d87a3b', tmin - 2, tmax + 2, 'chip temp ' + tmin + '-' + tmax + ' °C', 28);
    g.fillStyle = '#b3261e';
    rows.forEach(function (r, i) { if (+r[hi] || +r[pi]) { var x = pad + (W - 2 * pad) * i / Math.max(1, rows.length - 1); g.fillRect(x - 1, H - pad + 4, 3, 8); } });
    g.fillStyle = fg; g.fillText(rows[0][1].slice(11, 16), pad, H - 6); g.fillText(rows[rows.length - 1][1].slice(11, 16), W - pad - 34, H - 6);
    g.fillText(rows.length + ' samples; red ticks = something down', W / 2 - 90, H - 6);
  }

  function refresh() {
    fetch('/status.json').then(function (r) { return r.json(); }).then(function (s) {
      render(s);
      if (s.time) { var d = s.time.slice(0, 10).replace(/-/g, ''); $('today').textContent = s.time.slice(0, 10) + ' UTC'; fetch('/log/' + d + '.CSV').then(function (r) { return r.ok ? r.text() : ''; }).then(plot); }
    }).catch(function (e) { $('alarm').textContent = ' (no answer: ' + e + ')'; });
    fetch('/events').then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) { var l = t.trim().split('\n'); $('ev').textContent = l.slice(-40).join('\n'); });
  }
  refresh(); setInterval(refresh, 10000);
})();

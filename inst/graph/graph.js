// graph.js: draws each hr_graph() of a page from the data in it, and replays its
// run. It loads nothing, and all text from the data is set as text, never as markup.
(function () {
  "use strict";
  var NS = "http://www.w3.org/2000/svg", H = 46, made = 0;
  var fits = new Map(), pen = document.createElement("canvas").getContext("2d");
  pen.font = "600 15px system-ui, sans-serif";
  var still = window.matchMedia("(prefers-reduced-motion: reduce)");

  function put(node, attrs, kids) {
    Object.keys(attrs || {}).forEach(function (k) {
      if (k === "on") Object.keys(attrs.on).forEach(function (e) { node.addEventListener(e, attrs.on[e]); });
      else if (k === "disabled") node.disabled = attrs[k];
      else if (attrs[k] !== null) node.setAttribute(k, attrs[k]);
    });
    (kids || []).forEach(function (c) { if (c !== null) node.append(c); });
    return node;
  }
  function svg(tag, attrs, kids) { return put(document.createElementNS(NS, tag), attrs, kids); }
  function html(tag, attrs, kids) { return put(document.createElement(tag), attrs, kids); }

  function start(root) {
    var data = JSON.parse(root.querySelector('script[type="application/json"]').textContent);
    var id = "hr-graph-" + (++made), edit = data.edit;
    var nodes = data.nodes, links = data.links, frames = [];
    var pos = Object.create(null), size = { w: 0, h: 0 }, sel = null, at = -1, timer = null, from = null, anim = 0, lastWidth = 0;

    (data.run || []).forEach(function (r) { (frames[r.moment - 1] = frames[r.moment - 1] || []).push(r); });

    var pic = svg("svg", { role: "group", "aria-label": "Graph: " + data.title });
    var scroll = html("div", { "class": "hr-graph-scroll" }, [pic]);
    var bar = html("div", { "class": "hr-graph-bar" });
    var say = html("div", { "class": "hr-graph-say", "aria-live": "polite" });
    var side = html("div", { "class": "hr-graph-side" });
    var code = html("pre", { "class": "hr-graph-code", tabindex: 0 });
    var playable = frames.length > 0 || edit;
    root.replaceChildren(
      html("div", { "class": "hr-graph-box" }, [
        html("div", { "class": "hr-graph-main" }, playable ? [scroll, bar, say] : [scroll]), side]),
      html("p", { "class": "hr-graph-key" }, [key()]));
    if (edit) root.append(code);

    function key() {
      var has = function (t) { return links.some(function (l) { return l.type === t; }); };
      var out = ["Select a box to read about it. With a mouse, drag it to move it."];
      if (has("if") || has("back")) out.push("Solid line: always.");
      if (has("if")) out.push("Dashed: only in the case its label names.");
      if (has("back")) out.push("Dotted: goes back.");
      return out.join(" ");
    }
    function node(n) { return nodes.find(function (b) { return b.id === n; }); }
    // A name as it fits a box, and the width of that box.
    function fit(n) {
      if (fits.has(n)) return fits.get(n);
      var most = 160, letters = Array.from(n), out = n;
      while (pen.measureText(out).width > most && letters.length > 1) {
        letters.pop();
        out = letters.join("") + "\u2026";
      }
      var f = { text: out, w: Math.max(92, Math.min(190, pen.measureText(out).width + 30)) };
      fits.set(n, f);
      return f;
    }
    function wide(n) { return fit(n).w; }

    // Who starts, by the rule of a team: those nobody writes to, and one of each
    // circle that no other leads into.
    function starters(links) {
      var all = nodes.map(function (b) { return b.id; });
      function reach(a) {
        var seen = new Set(a), n = -1;
        while (n !== seen.size) {
          n = seen.size;
          links.forEach(function (l) { if (seen.has(l.from)) seen.add(l.to); });
        }
        return seen;
      }
      var out = all.filter(function (a) { return !links.some(function (l) { return l.to === a; }); });
      for (;;) {
        var seen = reach(out), rest = all.filter(function (a) { return !seen.has(a); });
        if (!rest.length) break;
        out.push(rest.reduce(function (b, a) { return reach([a]).size > reach([b]).size ? a : b; }));
      }
      return all.filter(function (a) { return out.includes(a); });
    }

    // Each box stands after those that lead to it. A link that goes back, or one
    // that closes a circle, has no say in it.
    function ranks() {
      var rank = Object.create(null), state = Object.create(null), forward = [];
      var ahead = links.filter(function (l) { return l.type !== "back" && l.from !== l.to; });
      function visit(n) {
        state[n] = 1;
        ahead.forEach(function (l) {
          if (l.from !== n || state[l.to] === 1) return;
          forward.push(l);
          if (!state[l.to]) visit(l.to);
        });
        state[n] = 2;
      }
      var first = starters(ahead);
      if (ahead.some(function (l) { return ahead.some(function (o) { return o.from === l.to && o.to === l.from; }); })) {
        // Agents that answer each other: by how many messages away each one is.
        first.forEach(function (n) { rank[n] = 0; });
        for (var q = first.slice(), i = 0; i < q.length; i++) {
          ahead.forEach(function (l) {
            if (l.from === q[i] && !(l.to in rank)) { rank[l.to] = rank[q[i]] + 1; q.push(l.to); }
          });
        }
        return rank;
      }
      first.concat(nodes.map(function (b) { return b.id; })).forEach(function (n) { if (!state[n]) visit(n); });
      nodes.forEach(function (b) { rank[b.id] = 0; });
      for (var k = 0; k < nodes.length; k++) {
        forward.forEach(function (l) { rank[l.to] = Math.max(rank[l.to], rank[l.from] + 1); });
      }
      return rank;
    }
    function layout() {
      var rank = ranks(), depth = 0, most = 0, widest = 0;
      nodes.forEach(function (b) { depth = Math.max(depth, rank[b.id] + 1); widest = Math.max(widest, wide(b.id)); });
      var rows = [];
      nodes.forEach(function (b) { (rows[rank[b.id]] = rows[rank[b.id]] || []).push(b.id); });
      var back = links.filter(function (l) { return l.type === "back"; }).map(function (l) { return l.from; });
      rows.forEach(function (r) {
        // The step a loop goes through stands off the line of the others.
        r.sort(function (a, b) { return back.includes(a) - back.includes(b); });
        most = Math.max(most, r.length);
      });
      var room = scroll.clientWidth || 640, labels = links.some(function (l) { return l.label; });
      var gap = labels ? 105 : 55, down = room < depth * (widest + gap);
      lastWidth = room;
      size.w = Math.max(room, down ? most * (widest + 26) : 0);
      size.h = down ? depth * 118 : Math.max(180, most * 124);
      pos = Object.create(null);
      rows.forEach(function (r, i) {
        r.forEach(function (n, k) {
          var along = (i + 0.5) / depth, across = (k + 0.5) / r.length;
          pos[n] = down ? { x: across * size.w, y: along * size.h } : { x: along * size.w, y: across * size.h };
        });
      });
      put(pic, { viewBox: "0 0 " + size.w + " " + size.h, width: size.w, height: size.h });
    }

    // The way of a link: straight where it can be, else bent round the boxes.
    function way(l) {
      var a = pos[l.from], b = pos[l.to];
      if (l.from === l.to) {
        var top = a.y - H / 2;
        return { d: "M" + (a.x + 14) + "," + top + "C" + (a.x + 46) + "," + (top - 42) + " " + (a.x - 46) + "," + (top - 42) +
          " " + (a.x - 17) + "," + (top - 7), mid: { x: a.x, y: Math.max(8, top - 32) } };
      }
      var dx = b.x - a.x, dy = b.y - a.y, d = Math.hypot(dx, dy) || 1;
      var two = links.some(function (o) { return o !== l && o.from === l.to && o.to === l.from; });
      var base = two ? Math.min(66, d * 0.42) : 0;
      function rim(p, c, n, more) {
        var x = c.x - p.x, y = c.y - p.y;
        var s = Math.min((wide(n) / 2 + more) / Math.abs(x || 1e-6), (H / 2 + more) / Math.abs(y || 1e-6));
        return { x: p.x + x * s, y: p.y + y * s };
      }
      function bend(k) {
        var c = { x: (a.x + b.x) / 2 - dy / d * k, y: (a.y + b.y) / 2 + dx / d * k };
        return { s: rim(a, c, l.from, 1), c: c, t: rim(b, c, l.to, 9), k: k };
      }
      function point(w, u) {
        var v = 1 - u;
        return { x: v * v * w.s.x + 2 * v * u * w.c.x + u * u * w.t.x, y: v * v * w.s.y + 2 * v * u * w.c.y + u * u * w.t.y };
      }
      function clear(w) {
        for (var u = 0.05; u < 1; u += 0.05) {
          var p = point(w, u);
          if (p.x < 2 || p.y < 2 || p.x > size.w - 2 || p.y > size.h - 2) return false;
          if (nodes.some(function (n) {
            return n.id !== l.from && n.id !== l.to && Math.abs(p.x - pos[n.id].x) < wide(n.id) / 2 + 5 &&
              Math.abs(p.y - pos[n.id].y) < H / 2 + 5;
          })) return false;
        }
        return true;
      }
      var tries = [base, 70, -70, 110, -110, 150, -150, 200, -200, 260, -260].map(bend);
      var w = tries.find(clear) || tries[0];
      return { d: "M" + w.s.x + "," + w.s.y + "Q" + w.c.x + "," + w.c.y + " " + w.t.x + "," + w.t.y, mid: point(w, two ? 0.26 : 0.5) };
    }

    function draw() {
      // Every box is made anew, so the one with the keyboard is found again.
      var had = pic.contains(document.activeElement) ? document.activeElement.getAttribute("data-id") : null;
      drawAll();
      if (had !== null) focusBox(had);
    }
    function drawAll() {
      var now = frames[at] || [];
      function head(name, colour) {
        return svg("marker", { id: id + name, viewBox: "0 0 10 10", refX: 7, refY: 5, markerWidth: 10, markerHeight: 10,
          markerUnits: "userSpaceOnUse", orient: "auto-start-reverse" }, [svg("path", { d: "M0,0L10,5L0,10z", fill: colour })]);
      }
      pic.replaceChildren(svg("defs", {}, [head("a", "#6f7b88"), head("b", "#b8500a")]));
      var labels = [];
      links.forEach(function (l) {
        var w = way(l), on = now.some(function (r) { return r.from === l.from && r.to === l.to; });
        var dim = sel && !on && l.from !== sel && l.to !== sel ? " hr-graph-dim" : "";
        l.path = svg("path", { d: w.d, "class": "hr-graph-link " + l.type + (on ? " on" : "") + dim,
          "marker-end": "url(#" + id + (on ? "b" : "a") + ")" });
        pic.append(l.path);
        var half = l.label ? l.label.length * 3.4 + 4 : 0;
        if (l.label) labels.push(svg("text", { x: Math.max(half, Math.min(size.w - half, w.mid.x)), y: w.mid.y, "class": "hr-graph-label" + dim }, [l.label]));
        if (edit) {
          pic.append(svg("path", { d: w.d, "class": "hr-graph-hit", on: { click: function () {
            links = links.filter(function (o) { return o !== l; });
            changed();
          } } }, [svg("title", {}, ["Remove this link"])]));
        }
      });
      var first = edit ? starters(links) : [];
      nodes.forEach(function (b) {
        var p = pos[b.id], w = wide(b.id), on = now.some(function (r) { return !(r.from && r.to) && (r.from || r.to) === b.id; });
        var near = !sel || on || b.id === sel || links.some(function (l) {
          return (l.from === sel && l.to === b.id) || (l.to === sel && l.from === b.id);
        });
        var g = svg("g", { "class": "hr-graph-node " + b.kind + (on ? " on" : "") + (sel === b.id ? " sel" : "") + (near ? "" : " hr-graph-dim"),
          transform: "translate(" + p.x + "," + p.y + ")", tabindex: 0, role: "button", "aria-pressed": String(sel === b.id),
          "aria-label": b.id + (b.job ? ". " + b.job : ""), "data-id": b.id }, [
          svg("rect", { x: -w / 2, y: -H / 2, width: w, height: H, rx: b.kind === "agent" ? H / 2 : 7 }),
          svg("text", {}, [fit(b.id).text]),
          first.includes(b.id) ? svg("text", { y: H / 2 + 13, "class": "hr-graph-start" }, ["starts"]) : null,
          fit(b.id).text !== b.id ? svg("title", {}, [b.id]) : null]);
        g.addEventListener("pointerdown", function (e) { if (e.button === 0) drag(e, b); });
        g.addEventListener("keydown", function (e) {
          if (e.key !== "Enter" && e.key !== " ") return;
          e.preventDefault();
          pick(b.id);
        });
        pic.append(g);
      });
      labels.forEach(function (t) { pic.append(t); });
    }
    function focusBox(n) {
      pic.querySelectorAll(".hr-graph-node").forEach(function (g) {
        if (g.getAttribute("data-id") === n) g.focus({ preventScroll: true });
      });
    }
    function drag(e, b) {
      e.preventDefault();
      // A name being typed is taken first: the box clicked may be the one it names.
      if (side.contains(document.activeElement)) document.activeElement.blur();
      // A finger scrolls the page. It selects a box, and does not drag it.
      var touch = e.pointerType === "touch", n = b.id;
      var x = e.clientX, y = e.clientY, p = pos[n], x0 = p.x, y0 = p.y, moved = false;
      function move(u) {
        if (u.pointerId !== e.pointerId) return;
        if (Math.hypot(u.clientX - x, u.clientY - y) > 4) moved = true;
        if (!moved || touch) return;
        p.x = Math.max(wide(n) / 2 + 3, Math.min(size.w - wide(n) / 2 - 3, x0 + u.clientX - x));
        p.y = Math.max(H / 2 + 3, Math.min(size.h - H / 2 - 3, y0 + u.clientY - y));
        draw();
      }
      function end(u) {
        if (u.pointerId !== e.pointerId) return;
        ["pointermove", "pointerup", "pointercancel"].forEach(function (k) { window.removeEventListener(k, k === "pointermove" ? move : end); });
        if (!moved && u.type === "pointerup") pick(n);
      }
      window.addEventListener("pointermove", move);
      window.addEventListener("pointerup", end);
      window.addEventListener("pointercancel", end);
    }
    function pick(n) {
      if (edit && from && from !== n) {
        var there = links.find(function (l) { return l.from === from && l.to === n; });
        if (there) links = links.filter(function (l) { return l !== there; });
        else links.push({ from: from, to: n, label: null, type: "then" });
        from = null;
        sel = n;
        changed();
      } else {
        from = null;
        sel = sel === n ? null : n;
        draw(); buttons(); said(); aside();
      }
      focusBox(n);
    }

    function go(k) {
      at = Math.max(-1, Math.min(frames.length - 1, k));
      draw(); buttons(); said();
      cancelAnimationFrame(anim);
      var moving = links.filter(function (l) { return (frames[at] || []).some(function (r) { return r.from === l.from && r.to === l.to; }); });
      if (!moving.length || still.matches) return;
      var dots = moving.map(function () { return svg("circle", { r: 7, "class": "hr-graph-dot" }); }), t0 = null;
      dots.forEach(function (d) { pic.append(d); });
      function tick(t) {
        if (t0 === null) t0 = t;
        var u = Math.min(1, (t - t0) / 900);
        moving.forEach(function (l, i) {
          if (!dots[i].isConnected) return;
          var p = l.path.getPointAtLength(l.path.getTotalLength() * u);
          put(dots[i], { cx: p.x, cy: p.y });
        });
        if (u < 1) anim = requestAnimationFrame(tick);
        else dots.forEach(function (d) { d.remove(); });
      }
      anim = requestAnimationFrame(tick);
    }
    function stop() { clearInterval(timer); timer = null; }
    function play() {
      if (timer) { stop(); buttons(); return; }
      go(at >= frames.length - 1 ? 0 : at + 1);
      timer = setInterval(function () {
        if (at >= frames.length - 1) { stop(); buttons(); } else go(at + 1);
      }, 2000);
      buttons();
    }
    function buttons() {
      var had = Array.prototype.indexOf.call(bar.children, document.activeElement);
      function button(text, off, act) { return html("button", { type: "button", disabled: off, on: { click: act } }, [text]); }
      if (edit) {
        bar.replaceChildren(
          button("Add an agent", false, add),
          button(from ? "Cancel the link" : "Link from the selected agent", !sel, function () { from = from ? null : sel; buttons(); said(); }),
          button("Remove the selected agent", !sel || nodes.length < 3, drop));
      } else {
        bar.replaceChildren(
          button(timer ? "Pause" : at >= 0 && at === frames.length - 1 ? "Play again" : "Play the run", false, play),
          button("Back", at < 0, function () { stop(); go(at - 1); }),
          button("Next", at === frames.length - 1, function () { stop(); go(at + 1); }),
          html("span", { "class": "hr-graph-count" }, [at < 0 ? frames.length + " moments" : (at + 1) + " of " + frames.length]));
      }
      if (had >= 0) {
        var b = bar.children[had];
        (b.disabled ? bar.querySelector("button:not(:disabled)") : b).focus({ preventScroll: true });
      }
    }
    function said() {
      if (edit) {
        say.textContent = from ? "Select the agent that " + from + " is to write to. If they are linked already, that link goes." :
          "Select an agent, then \u201cLink from the selected agent\u201d. Select a line to remove it. The code below follows.";
        return;
      }
      var now = frames[at];
      if (!now) { say.textContent = "Play the run, or step through it, to see what passed between the boxes."; return; }
      var texts = [];
      now.forEach(function (r) {
        if (r.text === null) return;
        var t = now.length === 1 ? r.text : (r.from && r.to ? r.from + " to " + r.to : r.from || "to " + r.to) + ": " + r.text;
        if (!texts.includes(t)) texts.push(t);
      });
      // Several boxes that hand over one input: it is said once.
      if (now.length > 1 && now.every(function (r) { return r.to && r.to === now[0].to && r.text === now[0].text; })) texts = [now[0].text];
      say.replaceChildren(html("strong", {}, [now[0].label || "Moment " + (at + 1)]), texts.join("\n"));
    }
    function part(t) { return html("p", { "class": "hr-graph-part" }, [t]); }
    function text(t) { return html("div", { "class": "hr-graph-text" }, [t]); }
    function aside() {
      var b = sel && node(sel), out = [];
      if (!b) {
        out.push(html("p", { "class": "hr-graph-name" }, [data.title]));
        if (edit) {
          var alone = nodes.filter(function (n) { return !links.some(function (l) { return l.from === n.id || l.to === n.id; }); });
          if (alone.length) out.push(html("p", {}, ["No link joins " + alone.map(function (n) { return n.id; }).join(" or ") + " to the team, and ag_team() refuses that."]));
          out.push(html("p", {}, ["Those marked \u201cstarts\u201d work in the first round."]));
        }
        out.push(html("p", {}, ["Select a box to read about it."]));
        side.replaceChildren.apply(side, out);
        return;
      }
      out.push(html("p", { "class": "hr-graph-name" }, [b.id]));
      if (edit) {
        out.push(part("Name"), html("input", { value: b.id, "aria-label": "Name", on: { change: function (e) { rename(b, e.target); } } }),
          part("Job, in words"), html("input", { value: b.job || "", "aria-label": "Job, in words", on: { input: function (e) { b.job = e.target.value; write(); } } }));
      } else {
        if (b.job) out.push(html("p", {}, [b.job]));
        (b.notes || "").split("\n").forEach(function (t) { if (t) out.push(html("p", {}, [t])); });
      }
      function ends(a, z) { return links.filter(function (l) { return l[a] === sel; }).map(function (l) { return l[z]; }).join(", "); }
      if (frames.length) {
        var got = [], gave = [];
        frames.forEach(function (f, i) {
          function take(list, r) {
            if (r.text !== null && !list.some(function (o) { return o.i === i && o.text === r.text; })) list.push({ i: i, text: r.text });
          }
          f.forEach(function (r) { if (r.to === sel) take(got, r); if (r.from === sel) take(gave, r); });
        });
        [["Was given", got], ["Said or returned", gave]].forEach(function (s) {
          if (!s[1].length) return;
          out.push(part(s[0]));
          s[1].forEach(function (o) { out.push(text((s[1].length > 1 ? "At " + (o.i + 1) + ": " : "") + o.text)); });
        });
      } else {
        out.push(part("Leads to"), text(ends("from", "to") || "nothing"), part("Comes after"), text(ends("to", "from") || "nothing, so it starts"));
      }
      side.replaceChildren.apply(side, out);
      side.scrollTop = 0;
    }

    function rename(b, input) {
      var v = input.value.trim(), low = v.toLowerCase();
      var fine = /^[A-Za-z][A-Za-z0-9_-]*$/.test(v) && !edit.taken.includes(low) &&
        !nodes.some(function (n) { return n !== b && n.id.toLowerCase() === low; });
      if (!fine) {
        input.value = b.id;
        say.textContent = "That name cannot be used. Take one that is free, of letters, digits, - and _, starting with a letter.";
        return;
      }
      var old = b.id;
      links.forEach(function (l) { if (l.from === old) l.from = v; if (l.to === old) l.to = v; });
      pos[v] = pos[old];
      b.id = v;
      if (sel === old) sel = v;
      if (from === old) from = v;
      // The panel stays as it is, but for its heading, so the keyboard stays in it.
      side.querySelector(".hr-graph-name").textContent = v;
      input.value = v;
      draw(); said(); write();
    }
    function add() {
      var k = 1, n;
      while (nodes.some(function (b) { return b.id.toLowerCase() === "agent" + k; })) k++;
      n = "agent" + k;
      nodes.push({ id: n, kind: "agent", job: "Say what this agent does.", notes: null });
      if (sel) links.push({ from: sel, to: n, label: null, type: "then" });
      sel = n;
      from = null;
      changed();
    }
    function drop() {
      nodes = nodes.filter(function (b) { return b.id !== sel; });
      links = links.filter(function (l) { return l.from !== sel && l.to !== sel; });
      sel = from = null;
      changed();
    }
    function changed() { layout(); draw(); buttons(); said(); aside(); write(); }
    function write() {
      if (!edit) return;
      var words = ["if", "else", "repeat", "while", "function", "for", "next", "break", "in", "TRUE", "FALSE", "NULL", "Inf", "NaN", "NA",
        "NA_integer_", "NA_real_", "NA_character_", "NA_complex_"];
      function fill(t, parts) { return t.replace(/\{(\w+)\}/g, function (all, k) { return k in parts ? parts[k] : all; }); }
      function each(k) { return links.map(function (l) { return JSON.stringify(l[k]); }).join(", "); }
      code.textContent = fill(edit.whole, { from: each("from"), to: each("to"), nodes: nodes.map(function (b) {
        return fill(edit.node, { name: words.includes(b.id) || b.id.includes("-") ? "`" + b.id + "`" : b.id,
          id: JSON.stringify(b.id), job: JSON.stringify(b.job || "") });
      }).join("\n") });
    }

    changed();
    new ResizeObserver(function () {
      if (Math.abs(scroll.clientWidth - lastWidth) > 1) { layout(); draw(); }
    }).observe(scroll);
  }

  function all() {
    document.querySelectorAll(".hr-graph").forEach(function (g) { 
      if (!g.querySelector('script[type="application/json"]')) return;
      // One that cannot be drawn leaves the others alone.
      try { start(g); } catch (e) { console.error(e); }
    });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", all); else all();
})();

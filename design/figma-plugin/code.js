// Omni — Studio Signal
// Figma development plugin: builds the design system and all app screens
// as editable frames, components and paint styles.

(async () => {
  // ---------- palette ----------
  const C = {
    ink: '#0B0D0F',
    sidebar: '#101418',
    panel: '#12161A',
    raised: '#1A1F25',
    raised2: '#222830',
    text: '#F2F5F7',
    muted: '#98A2AC',
    faint: '#6B7681',
    hairline: '#FFFFFF',
    signal: '#FF5A36',
    signalInk: '#0B0D0F',
    mint: '#3DD9B8',
    sky: '#6AA8FF',
    amber: '#FFB454',
    danger: '#FF5D5D',
    lightInk: '#F4F2ED',
    lightPanel: '#ECE9E2',
    lightRaised: '#FFFFFF',
    lightText: '#14181C',
    lightMuted: '#5F6A75',
  };

  const rgb = (hex) => {
    const h = hex.replace('#', '');
    return {
      r: parseInt(h.slice(0, 2), 16) / 255,
      g: parseInt(h.slice(2, 4), 16) / 255,
      b: parseInt(h.slice(4, 6), 16) / 255,
    };
  };
  const solid = (hex, opacity = 1) => ({ type: 'SOLID', color: rgb(hex), opacity });

  // ---------- fonts ----------
  const available = await figma.listAvailableFontsAsync();
  const familyHas = (family) => available.some((f) => f.fontName.family === family);
  const pickFamily = (candidates) => candidates.find(familyHas) || 'Inter';
  const displayFamily = pickFamily(['SF Pro Display', 'SF Pro Text', 'Helvetica Neue', 'Inter']);
  const textFamily = pickFamily(['SF Pro Text', 'Helvetica Neue', 'Inter']);
  const monoFamily = pickFamily(['SF Mono', 'Roboto Mono', 'Menlo', 'Inter']);

  async function loadFont(family, styles) {
    for (const style of styles) {
      try {
        const fontName = { family, style };
        await figma.loadFontAsync(fontName);
        return fontName;
      } catch (e) {
        // try next style
      }
    }
    const fallback = { family: 'Inter', style: 'Regular' };
    await figma.loadFontAsync(fallback);
    return fallback;
  }

  const F = {
    display: await loadFont(displayFamily, ['Semibold', 'Semi Bold', 'SemiBold', 'Bold', 'Medium']),
    displayBold: await loadFont(displayFamily, ['Bold', 'Semibold', 'Semi Bold']),
    regular: await loadFont(textFamily, ['Regular']),
    medium: await loadFont(textFamily, ['Medium', 'Regular']),
    semibold: await loadFont(textFamily, ['Semibold', 'Semi Bold', 'Medium']),
    mono: await loadFont(monoFamily, ['Regular', 'Medium']),
    monoMedium: await loadFont(monoFamily, ['Medium', 'Semibold', 'Regular']),
  };

  // ---------- icons ----------
  const ICONS = {
    waveform: ['M4 10v4', 'M8 7v10', 'M12 4v16', 'M16 7v10', 'M20 10v4'],
    mic: ['M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3Z', 'M5 11a7 7 0 0 0 14 0', 'M12 18v3', 'M8 21h8'],
    clipboard: ['M9 4h6a1 1 0 0 1 1 1v1H8V5a1 1 0 0 1 1-1Z', 'M8 6H6a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-2'],
    camera: ['M4 8a2 2 0 0 1 2-2h2l1.5-2h5L16 6h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8Z', 'M12 16a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7Z'],
    settings: ['M4 7h10', 'M18 7h2', 'M4 17h2', 'M10 17h10', 'M14 5v4', 'M8 15v4'],
    search: ['M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14Z', 'M20 20l-4-4'],
    copy: ['M9 9h10v12H9z', 'M5 15V3h10'],
    paste: ['M9 4h6v3H9z', 'M7 5H5v16h14V5h-2', 'M9 12h6', 'M9 16h4'],
    x: ['M6 6l12 12', 'M18 6L6 18'],
    check: ['M5 12l4 4L19 6'],
    arrow: ['M5 19L19 5', 'M11 5h8v8'],
    line: ['M5 19L19 5'],
    square: ['M5 5h14v14H5z'],
    circle: ['M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18Z'],
    text: ['M5 6h14', 'M12 6v12', 'M9 18h6'],
    pencil: ['M4 20l4-1 10-10-3-3L5 16l-1 4Z', 'M13 7l3 3'],
    highlighter: ['M9 15l-3 3v2h3l3-3', 'M14 4l6 6-7 7-6-6 7-7Z'],
    blur: ['M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11Z'],
    redact: ['M4 7h16v10H4z', 'M7 10l3 4', 'M13 10l3 4', 'M18 10l2 3'],
    undo: ['M9 7H5V3', 'M5 7a8 8 0 1 1 2 12'],
    redo: ['M15 7h4V3', 'M19 7a8 8 0 1 0-2 12'],
    save: ['M5 4h11l3 3v13H5V4Z', 'M8 4v6h8V4', 'M8 20v-6h8v6'],
    pin: ['M9 4h6l-1 6 3 3H7l3-3-1-6Z', 'M12 13v7'],
    trash: ['M4 7h16', 'M9 7V4h6v3', 'M7 7l1 13h8l1-13'],
    eye: ['M2 12s4-6 10-6 10 6 10 6-4 6-10 6-10-6-10-6Z', 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6Z'],
    chevron: ['M9 6l6 6-6 6'],
    lock: ['M6 11h12v9H6z', 'M8 11V8a4 4 0 0 1 8 0v3'],
    keyboard: ['M3 6h18v12H3z', 'M6 10h.01', 'M10 10h.01', 'M14 10h.01', 'M18 10h.01', 'M7 14h10'],
    globe: ['M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18Z', 'M3 12h18', 'M12 3c3 3 3 15 0 18', 'M12 3c-3 3-3 15 0 18'],
    spark: ['M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8L12 3Z'],
  };

  function addIcon(parent, name, x, y, size, color, opacity = 1) {
    const paths = ICONS[name] || ICONS.circle;
    const svg = `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">${paths
      .map((d) => `<path d="${d}" stroke="${color}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>`)
      .join('')}</svg>`;
    const node = figma.createNodeFromSvg(svg);
    parent.appendChild(node);
    node.x = x;
    node.y = y;
    node.opacity = opacity;
    node.clipsContent = false;
    return node;
  }

  // ---------- primitives ----------
  function makeFrame(parent, name, x, y, w, h, opts = {}) {
    const f = figma.createFrame();
    f.name = name;
    parent.appendChild(f);
    f.x = x;
    f.y = y;
    f.resize(w, h);
    f.fills = opts.fills
      ? opts.fills
      : opts.fill
        ? [solid(opts.fill, opts.fillOpacity === undefined ? 1 : opts.fillOpacity)]
        : [];
    f.strokes = opts.stroke ? [solid(opts.stroke, opts.strokeOpacity === undefined ? 1 : opts.strokeOpacity)] : [];
    if (opts.stroke) {
      f.strokeWeight = opts.strokeWeight === undefined ? 1 : opts.strokeWeight;
      f.strokeAlign = 'INSIDE';
    }
    f.cornerRadius = opts.radius === undefined ? 0 : opts.radius;
    f.clipsContent = opts.clip === undefined ? false : opts.clip;
    if (opts.effects) f.effects = opts.effects;
    return f;
  }

  function makeRect(parent, name, x, y, w, h, fill, radius = 0, opacity = 1) {
    const r = figma.createRectangle();
    r.name = name;
    parent.appendChild(r);
    r.x = x;
    r.y = y;
    r.resize(w, h);
    r.fills = fill ? [solid(fill, opacity)] : [];
    r.cornerRadius = radius;
    return r;
  }

  function makeEllipse(parent, name, x, y, w, h, fill, opacity = 1) {
    const e = figma.createEllipse();
    e.name = name;
    parent.appendChild(e);
    e.x = x;
    e.y = y;
    e.resize(w, h);
    e.fills = fill ? [solid(fill, opacity)] : [];
    return e;
  }

  function addText(parent, str, x, y, opts = {}) {
    const t = figma.createText();
    parent.appendChild(t);
    t.fontName = opts.font || F.regular;
    t.fontSize = opts.size || 13;
    t.characters = str;
    t.fills = [solid(opts.fill || C.text, opts.opacity === undefined ? 1 : opts.opacity)];
    if (opts.width) {
      t.textAutoResize = 'HEIGHT';
      t.resize(opts.width, opts.height || 10);
    } else {
      t.textAutoResize = 'WIDTH_AND_HEIGHT';
    }
    if (opts.lineHeight) t.lineHeight = { unit: 'PIXELS', value: opts.lineHeight };
    if (opts.letterSpacing) t.letterSpacing = { unit: 'PIXELS', value: opts.letterSpacing };
    if (opts.align) t.textAlignHorizontal = opts.align;
    t.x = x;
    t.y = y;
    return t;
  }

  function addGlass(parent, name, x, y, w, h, opts = {}) {
    const top = opts.fillOpacity === undefined ? 0.12 : opts.fillOpacity;
    return makeFrame(parent, name, x, y, w, h, {
      fills: [
        {
          type: 'GRADIENT_LINEAR',
          gradientTransform: [[1, 0, 0], [0, 1, 0]],
          gradientStops: [
            { position: 0, color: { r: 1, g: 1, b: 1, a: top } },
            { position: 1, color: { r: 1, g: 1, b: 1, a: 0.02 } },
          ],
        },
      ],
      stroke: '#FFFFFF',
      strokeOpacity: opts.strokeOpacity === undefined ? 0.14 : opts.strokeOpacity,
      strokeWeight: 1,
      radius: opts.radius === undefined ? 16 : opts.radius,
      effects: [
        { type: 'BACKGROUND_BLUR', radius: opts.blur || 24, visible: true },
        {
          type: 'DROP_SHADOW',
          color: { r: 0, g: 0, b: 0, a: opts.shadowAlpha === undefined ? 0.28 : opts.shadowAlpha },
          offset: { x: 0, y: opts.shadowY === undefined ? 10 : opts.shadowY },
          radius: opts.shadowRadius === undefined ? 28 : opts.shadowRadius,
          spread: 0,
          visible: true,
          blendMode: 'NORMAL',
        },
      ],
    });
  }

  function addKeycap(parent, label, x, y) {
    const w = Math.max(28, label.length * 7 + 16);
    const f = makeFrame(parent, 'Keycap ' + label, x, y, w, 22, {
      fill: C.raised,
      radius: 6,
      stroke: C.hairline,
      strokeOpacity: 0.12,
    });
    addText(f, label, 0, 3, { font: F.mono, size: 11, fill: C.text, width: w, align: 'CENTER' });
    return f;
  }

  function addButton(parent, x, y, w, h, label, style = 'primary', iconName) {
    let fill = null;
    let textColor = C.text;
    let stroke = null;
    let strokeOpacity = 0;
    if (style === 'primary') {
      fill = C.signal;
      textColor = C.signalInk;
    } else if (style === 'secondary') {
      fill = C.raised;
      textColor = C.text;
      stroke = C.hairline;
      strokeOpacity = 0.12;
    } else if (style === 'ghost') {
      textColor = C.muted;
    }
    const f = makeFrame(parent, 'Button / ' + label, x, y, w, h, {
      fill,
      radius: 10,
      stroke,
      strokeOpacity,
    });
    if (iconName) {
      addIcon(f, iconName, 12, (h - 16) / 2, 16, textColor);
      addText(f, label, 34, (h - 18) / 2, { font: F.semibold, size: 13, fill: textColor });
    } else {
      addText(f, label, 0, (h - 18) / 2, {
        font: F.semibold,
        size: 13,
        fill: textColor,
        width: w,
        align: 'CENTER',
      });
    }
    return f;
  }

  function addChip(parent, x, y, label, active = false, color = C.signal) {
    const w = label.length * 7 + 24;
    const f = makeFrame(parent, 'Chip / ' + label, x, y, w, 26, {
      fill: active ? color : C.raised,
      fillOpacity: active ? 0.18 : 1,
      radius: 8,
      stroke: active ? color : C.hairline,
      strokeOpacity: active ? 0.35 : 0.1,
    });
    addText(f, label, 0, 5, {
      font: F.medium,
      size: 11,
      fill: active ? color : C.muted,
      width: w,
      align: 'CENTER',
    });
    return f;
  }

  function addToggle(parent, x, y, on) {
    const f = makeFrame(parent, 'Toggle ' + (on ? 'on' : 'off'), x, y, 36, 20, {
      fill: on ? C.mint : C.raised2,
      radius: 10,
      stroke: C.hairline,
      strokeOpacity: 0.12,
    });
    makeEllipse(f, 'Knob', on ? 18 : 2, 2, 16, 16, on ? C.ink : C.text, 1);
    return f;
  }

  function addWaveform(parent, x, y, w, h, color, active = true, opacity = 1) {
    const count = 17;
    const barW = 3;
    const gap = (w - count * barW) / (count - 1);
    const pattern = active
      ? [0.22, 0.48, 0.78, 0.42, 0.94, 0.58, 0.34, 0.7, 1.0, 0.64, 0.38, 0.82, 0.52, 0.3, 0.72, 0.46, 0.22]
      : [0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18, 0.18];
    const bars = [];
    for (let i = 0; i < count; i++) {
      const bh = Math.max(3, pattern[i] * h);
      bars.push(
        makeRect(parent, `Bar ${i + 1}`, x + i * (barW + gap), y + (h - bh) / 2, barW, bh, color, 2, opacity)
      );
    }
    return bars;
  }

  function addTrafficLights(parent, x, y) {
    const colors = ['#FF5F57', '#FEBC2E', '#28C840'];
    colors.forEach((c, i) => makeEllipse(parent, 'Traffic ' + (i + 1), x + i * 20, y, 12, 12, c, 1));
  }

  function addBrandMark(parent, x, y, size = 36) {
    const f = makeFrame(parent, 'Brand mark', x, y, size, size, {
      fill: C.raised,
      radius: 11,
      stroke: C.hairline,
      strokeOpacity: 0.12,
    });
    const bars = [0.34, 0.62, 1, 0.62, 0.34];
    const bw = 3;
    const gap = (size - 16 - bars.length * bw) / (bars.length - 1);
    bars.forEach((v, i) => {
      const bh = v * (size - 16);
      makeRect(f, `Mark bar ${i + 1}`, 8 + i * (bw + gap), (size - bh) / 2, bw, bh, C.signal, 2);
    });
    return f;
  }

  function addSectionLabel(parent, text, x, y) {
    addText(parent, text, x, y, { font: F.semibold, size: 12, fill: C.muted });
  }

  // ---------- styles ----------
  const paintStyles = {};
  const palette = {
    'Ink': C.ink,
    'Sidebar': C.sidebar,
    'Panel': C.panel,
    'Raised': C.raised,
    'Text': C.text,
    'Muted': C.muted,
    'Signal': C.signal,
    'Mint': C.mint,
    'Sky': C.sky,
    'Amber': C.amber,
  };
  for (const [name, hex] of Object.entries(palette)) {
    const s = figma.createPaintStyle();
    s.name = 'Omni/' + name;
    s.paints = [solid(hex, 1)];
    paintStyles[name] = s;
  }

  const textStyles = {};
  const textDefs = {
    Display: { font: F.display, size: 28, lineHeight: 34 },
    Heading: { font: F.display, size: 20, lineHeight: 26 },
    Title: { font: F.semibold, size: 15, lineHeight: 20 },
    Body: { font: F.regular, size: 13, lineHeight: 19 },
    Caption: { font: F.regular, size: 11, lineHeight: 15 },
    Mono: { font: F.mono, size: 11, lineHeight: 15 },
  };
  for (const [name, d] of Object.entries(textDefs)) {
    const s = figma.createTextStyle();
    s.name = 'Omni/' + name;
    s.fontName = d.font;
    s.fontSize = d.size;
    s.lineHeight = { unit: 'PIXELS', value: d.lineHeight };
    textStyles[name] = s;
  }

  // ---------- page ----------
  // Не перезаписываем страницу, если плагин уже запускали: создаём следующую.
  let pageName = 'Omni Design';
  let suffix = 2;
  while (figma.root.children.some((p) => p.type === 'PAGE' && p.name === pageName)) {
    pageName = 'Omni Design ' + suffix;
    suffix += 1;
  }
  const page = figma.createPage();
  page.name = pageName;
  figma.currentPage = page;

  // =====================================================================
  // 1. DESIGN SYSTEM
  // =====================================================================
  const cover = makeFrame(page, '00 / Design System', 0, 0, 1440, 1040, {
    fill: C.ink,
    radius: 20,
    clip: true,
  });

  addBrandMark(cover, 64, 52, 40);
  addText(cover, 'Omni', 120, 48, { font: F.display, size: 30, fill: C.text });
  addText(cover, 'Studio Signal · дизайн-система', 120, 84, { font: F.regular, size: 14, fill: C.muted });

  // Palette
  addSectionLabel(cover, 'Цвет', 64, 150);
  const darkSwatches = [
    ['ink', C.ink],
    ['sidebar', C.sidebar],
    ['panel', C.panel],
    ['raised', C.raised],
    ['signal', C.signal],
    ['mint', C.mint],
    ['sky', C.sky],
    ['amber', C.amber],
  ];
  darkSwatches.forEach(([name, hex], i) => {
    const x = 64 + i * 164;
    makeFrame(cover, 'Swatch dark ' + name, x, 180, 144, 72, {
      fill: hex,
      radius: 12,
      stroke: C.hairline,
      strokeOpacity: 0.12,
    });
    addText(cover, name, x, 262, { font: F.medium, size: 12, fill: C.text });
    addText(cover, hex, x, 280, { font: F.mono, size: 10, fill: C.faint });
  });

  addSectionLabel(cover, 'Светлая тема', 64, 326);
  const lightSwatches = [
    ['light ink', C.lightInk],
    ['light panel', C.lightPanel],
    ['light raised', C.lightRaised],
    ['light text', C.lightText],
  ];
  lightSwatches.forEach(([name, hex], i) => {
    const x = 64 + i * 164;
    makeFrame(cover, 'Swatch light ' + name, x, 356, 144, 72, {
      fill: hex,
      radius: 12,
      stroke: C.hairline,
      strokeOpacity: 0.12,
    });
    addText(cover, name, x, 438, { font: F.medium, size: 12, fill: C.text });
    addText(cover, hex, x, 456, { font: F.mono, size: 10, fill: C.faint });
  });

  // Typography
  addSectionLabel(cover, 'Типографика', 720, 150);
  addText(cover, 'Голос как инструмент', 720, 180, { font: F.display, size: 32, fill: C.text });
  addText(cover, 'Диктовка, буфер и скриншоты в одном окне', 720, 228, {
    font: F.display,
    size: 20,
    fill: C.text,
  });
  addText(cover, 'Основной текст интерфейса, 13 px, спокойный ритм строк.', 720, 270, {
    font: F.regular,
    size: 13,
    fill: C.muted,
  });
  addText(cover, '0:04 · 24 слова · 148 символов', 720, 302, { font: F.mono, size: 11, fill: C.faint });

  // Components
  addSectionLabel(cover, 'Компоненты', 64, 540);
  addButton(cover, 64, 574, 164, 40, 'Начать диктовку', 'primary', 'mic');
  addButton(cover, 240, 574, 132, 40, 'Копировать', 'secondary', 'copy');
  addButton(cover, 384, 574, 96, 40, 'Вставить', 'ghost');
  addChip(cover, 500, 581, 'Все', true, C.signal);
  addChip(cover, 556, 581, 'Текст', false);
  addChip(cover, 624, 581, 'Изображения', false);
  addKeycap(cover, '⌥ Space', 64, 640);
  addToggle(cover, 180, 641, true);
  addToggle(cover, 232, 641, false);
  addWaveform(cover, 300, 630, 220, 44, C.signal, true);
  addWaveform(cover, 548, 630, 220, 44, C.muted, false, 0.45);

  // Pill component on cover
  const coverPill = addGlass(cover, 'Record pill', 820, 574, 320, 52, { radius: 26 });
  makeEllipse(coverPill, 'Record halo', 14, 18, 16, 16, C.signal, 0.2);
  makeEllipse(coverPill, 'Record dot', 18, 22, 8, 8, C.signal, 1);
  addWaveform(coverPill, 42, 12, 164, 28, C.signal, true);
  addText(coverPill, '0:04', 220, 18, { font: F.mono, size: 12, fill: C.text });
  makeFrame(coverPill, 'Cancel', 278, 12, 28, 28, { fill: '#FFFFFF', fillOpacity: 0.06, radius: 14, stroke: '#FFFFFF', strokeOpacity: 0.12 });
  addIcon(coverPill, 'x', 285, 19, 14, C.muted);

  // Principles
  addSectionLabel(cover, 'Принципы', 64, 760);
  const principles = [
    'Один акцент на экран: signal только для записи, mint для буфера, sky для скриншотов.',
    'Стекло только на плавающих слоях: плашка, пикер, редактор, меню-бар.',
    'Никаких капс-надзаголовков, градиентного текста и эмодзи вместо иконок.',
    'Копия глаголами: «Начать диктовку», «Скопировать», «Сохранить».',
  ];
  principles.forEach((p, i) => {
    addText(cover, p, 64, 792 + i * 28, { font: F.regular, size: 13, fill: C.muted, width: 760 });
  });

  // =====================================================================
  // 2. MAIN WINDOW BASE
  // =====================================================================
  const NAV = [
    { id: 'dictation', title: 'Диктовка', sub: 'Голос в текст', icon: 'mic', color: C.signal },
    { id: 'clipboard', title: 'Буфер', sub: 'История копий', icon: 'clipboard', color: C.mint },
    { id: 'screenshot', title: 'Скриншоты', sub: 'Захват и разметка', icon: 'camera', color: C.sky },
  ];

  function buildMainWindow(name, x, y, activeId) {
    const win = makeFrame(page, name, x, y, 960, 620, {
      fill: C.ink,
      radius: 18,
      clip: true,
      stroke: C.hairline,
      strokeOpacity: 0.12,
      effects: [
        { type: 'DROP_SHADOW', color: { r: 0, g: 0, b: 0, a: 0.35 }, offset: { x: 0, y: 16 }, radius: 40, spread: 0, visible: true, blendMode: 'NORMAL' },
      ],
    });
    // title bar
    makeRect(win, 'Title bar', 0, 0, 960, 44, C.ink);
    addTrafficLights(win, 18, 16);
    addText(win, 'Omni', 0, 15, { font: F.medium, size: 12, fill: C.faint, width: 960, align: 'CENTER' });
    makeRect(win, 'Title divider', 0, 44, 960, 1, C.hairline, 0, 0.08);

    // sidebar
    const side = makeFrame(win, 'Sidebar', 0, 44, 232, 576, { fill: C.sidebar });
    makeRect(side, 'Sidebar divider', 231, 0, 1, 576, C.hairline, 0, 0.08);
    addBrandMark(side, 20, 22, 36);
    addText(side, 'Omni', 66, 22, { font: F.semibold, size: 17, fill: C.text });
    addText(side, 'Голос, буфер, скриншоты', 66, 44, { font: F.regular, size: 10, fill: C.faint });

    NAV.forEach((item, i) => {
      const active = item.id === activeId;
      const y = 112 + i * 72;
      const row = makeFrame(side, 'Nav / ' + item.title, 12, y, 208, 62, {
        fill: active ? C.raised : null,
        radius: 12,
        stroke: active ? C.hairline : null,
        strokeOpacity: 0.1,
      });
      const tile = makeFrame(row, 'Icon tile', 12, 15, 32, 32, {
        fill: item.color,
        fillOpacity: active ? 0.18 : 0.1,
        radius: 9,
      });
      addIcon(tile, item.icon, 8, 8, 16, item.color);
      addText(row, item.title, 54, 12, { font: F.medium, size: 14, fill: active ? C.text : C.muted });
      addText(row, item.sub, 54, 33, { font: F.regular, size: 11, fill: C.faint });
      if (active) makeEllipse(row, 'Active dot', 188, 28, 6, 6, item.color, 1);
    });

    makeRect(side, 'Footer divider', 16, 512, 200, 1, C.hairline, 0, 0.08);
    addKeycap(side, '⌥ Space', 16, 530);
    addText(side, 'Диктовка', 100, 533, { font: F.regular, size: 11, fill: C.faint });
    addText(side, 'v1.0', 176, 533, { font: F.mono, size: 10, fill: C.faint });

    // detail
    const detail = makeFrame(win, 'Detail', 232, 44, 728, 576, { fill: '#0E1114' });
    return { win, detail };
  }

  function detailHeader(detail, title, subtitle) {
    addText(detail, title, 28, 24, { font: F.display, size: 24, fill: C.text });
    addText(detail, subtitle, 28, 58, { font: F.regular, size: 13, fill: C.muted });
    const gear = makeFrame(detail, 'Settings button', 664, 24, 36, 36, {
      fill: C.raised,
      radius: 10,
      stroke: C.hairline,
      strokeOpacity: 0.1,
    });
    addIcon(gear, 'settings', 10, 10, 16, C.muted);
  }

  // =====================================================================
  // 3. DICTATION
  // =====================================================================
  const dict = buildMainWindow('01 / Main · Диктовка', 1520, 0, 'dictation');
  detailHeader(dict.detail, 'Диктовка', 'Нажмите ⌥ Space в любом приложении');

  // status panel
  const status = makeFrame(dict.detail, 'Status panel', 28, 96, 672, 148, {
    fill: C.panel,
    radius: 16,
    stroke: C.hairline,
    strokeOpacity: 0.08,
  });
  makeEllipse(status, 'Status dot', 20, 22, 8, 8, C.signal, 1);
  addText(status, 'Готов к диктовке', 38, 14, { font: F.semibold, size: 18, fill: C.text });
  addText(status, 'Русский · распознавание на устройстве', 38, 42, { font: F.regular, size: 12, fill: C.muted });
  addWaveform(status, 20, 84, 300, 40, C.signal, true);
  addButton(status, 492, 48, 160, 40, 'Начать диктовку', 'primary', 'mic');
  addText(status, 'или удерживайте клавишу', 492, 96, { font: F.regular, size: 11, fill: C.faint });

  // transcript panel
  const transcript = makeFrame(dict.detail, 'Transcript panel', 28, 260, 672, 176, {
    fill: C.panel,
    radius: 16,
    stroke: C.hairline,
    strokeOpacity: 0.08,
  });
  addText(transcript, 'Последняя расшифровка', 20, 16, { font: F.semibold, size: 14, fill: C.text });
  addButton(transcript, 436, 12, 112, 28, 'Копировать', 'ghost', 'copy');
  addButton(transcript, 556, 12, 100, 28, 'Вставить', 'ghost', 'paste');
  addText(
    transcript,
    'Привет, это тест диктовки. Проверяем, как работает распознавание и пунктуация.',
    20,
    54,
    { font: F.regular, size: 15, fill: C.text, width: 630, lineHeight: 24 }
  );
  addChip(transcript, 20, 132, '24 слова', false);
  addChip(transcript, 104, 132, '148 символов', false);
  addChip(transcript, 220, 132, '0:07', false);

  // history
  addText(dict.detail, 'История', 28, 452, { font: F.semibold, size: 14, fill: C.text });
  addText(dict.detail, 'Словарь брендов', 594, 454, { font: F.medium, size: 12, fill: C.signal });
  const historyRows = [
    ['14:32', 'Проверяем, как работает распознавание и пунктуация.', '0:07'],
    ['13:18', 'Грок бот, добавь в словарь XAUUSD и NVIDIA.', '0:05'],
  ];
  historyRows.forEach(([time, text, dur], i) => {
    const y = 484 + i * 44;
    makeRect(dict.detail, 'History divider ' + i, 28, y - 8, 672, 1, C.hairline, 0, 0.06);
    addText(dict.detail, time, 28, y + 4, { font: F.mono, size: 11, fill: C.faint });
    addText(dict.detail, text, 92, y + 2, { font: F.regular, size: 13, fill: C.text, width: 500 });
    addText(dict.detail, dur, 640, y + 4, { font: F.mono, size: 11, fill: C.faint });
  });

  // =====================================================================
  // 4. CLIPBOARD
  // =====================================================================
  const clip = buildMainWindow('02 / Main · Буфер', 1520, 700, 'clipboard');
  detailHeader(clip.detail, 'Буфер обмена', 'История копирований с поиском и закреплением');

  const search = makeFrame(clip.detail, 'Search field', 380, 28, 320, 36, {
    fill: C.raised,
    radius: 10,
    stroke: C.hairline,
    strokeOpacity: 0.1,
  });
  addIcon(search, 'search', 10, 10, 16, C.faint);
  addText(search, 'Найти в истории', 34, 9, { font: F.regular, size: 12, fill: C.faint });

  addChip(clip.detail, 28, 92, 'Все', true, C.mint);
  addChip(clip.detail, 78, 92, 'Текст', false);
  addChip(clip.detail, 142, 92, 'Изображения', false);

  const entries = [
    { icon: 'text', title: 'Привет, это тест диктовки. Проверяем…', meta: 'Текст · 14:32', pin: true },
    { icon: 'camera', title: 'Снимок экрана 1440×900', meta: 'Изображение · 14:28', pin: false },
    { icon: 'text', title: 'grok bot, XAUUSD, NVIDIA', meta: 'Текст · 13:18', pin: false },
    { icon: 'text', title: 'https://github.com/cjpais/Handy', meta: 'Ссылка · 12:54', pin: false },
    { icon: 'text', title: 'Заметка по релизу 1.0', meta: 'Текст · 11:40', pin: false },
  ];
  entries.forEach((e, i) => {
    const y = 132 + i * 78;
    const row = makeFrame(clip.detail, 'Entry ' + (i + 1), 28, y, 344, 70, {
      fill: i === 0 ? C.raised : null,
      radius: 12,
      stroke: i === 0 ? C.hairline : null,
      strokeOpacity: 0.1,
    });
    const tile = makeFrame(row, 'Type tile', 12, 18, 34, 34, {
      fill: e.icon === 'camera' ? C.sky : C.mint,
      fillOpacity: 0.14,
      radius: 9,
    });
    addIcon(tile, e.icon === 'camera' ? 'camera' : 'text', 9, 9, 16, e.icon === 'camera' ? C.sky : C.mint);
    addText(row, e.title, 58, 14, { font: F.medium, size: 12, fill: C.text, width: 240 });
    addText(row, e.meta, 58, 40, { font: F.mono, size: 10, fill: C.faint });
    if (e.pin) addIcon(row, 'pin', 310, 16, 14, C.mint);
  });

  const preview = makeFrame(clip.detail, 'Preview', 392, 132, 308, 400, {
    fill: C.panel,
    radius: 16,
    stroke: C.hairline,
    strokeOpacity: 0.08,
  });
  addText(preview, 'Предпросмотр', 20, 18, { font: F.semibold, size: 13, fill: C.text });
  addText(
    preview,
    'Привет, это тест диктовки. Проверяем, как работает распознавание и пунктуация.',
    20,
    54,
    { font: F.regular, size: 14, fill: C.text, width: 268, lineHeight: 22 }
  );
  makeRect(preview, 'Preview divider', 20, 176, 268, 1, C.hairline, 0, 0.08);
  addText(preview, 'Скопировано сегодня в 14:32', 20, 194, { font: F.regular, size: 11, fill: C.faint });
  addButton(preview, 20, 340, 124, 38, 'Копировать', 'primary', 'copy');
  addButton(preview, 156, 340, 132, 38, 'Вставить', 'secondary', 'paste');

  // =====================================================================
  // 5. SCREENSHOTS
  // =====================================================================
  const shot = buildMainWindow('03 / Main · Скриншоты', 1520, 1400, 'screenshot');
  detailHeader(shot.detail, 'Скриншоты', 'Захват, разметка и распознавание текста');

  function captureCard(parent, x, y, title, sub, icon, color) {
    const card = makeFrame(parent, 'Capture / ' + title, x, y, 326, 132, {
      fill: C.panel,
      radius: 16,
      stroke: C.hairline,
      strokeOpacity: 0.08,
    });
    const tile = makeFrame(card, 'Capture tile', 20, 20, 42, 42, {
      fill: color,
      fillOpacity: 0.16,
      radius: 12,
    });
    addIcon(tile, icon, 11, 11, 20, color);
    addText(card, title, 20, 74, { font: F.semibold, size: 16, fill: C.text });
    addText(card, sub, 20, 100, { font: F.regular, size: 12, fill: C.muted });
    return card;
  }
  captureCard(shot.detail, 28, 96, 'Выделить область', '⇧⌘2 · выделите мышью', 'camera', C.sky);
  captureCard(shot.detail, 374, 96, 'Весь экран', 'Снимок текущего дисплея', 'square', C.sky);

  const recent = makeFrame(shot.detail, 'Recent screenshot', 28, 248, 672, 190, {
    fill: C.panel,
    radius: 16,
    stroke: C.hairline,
    strokeOpacity: 0.08,
  });
  // mock thumbnail
  const thumb = makeFrame(recent, 'Thumbnail', 20, 20, 280, 150, {
    fill: '#F7F6F2',
    radius: 10,
    clip: true,
    stroke: C.hairline,
    strokeOpacity: 0.1,
  });
  makeRect(thumb, 'Thumb top', 0, 0, 280, 24, '#E9E6DF');
  addText(thumb, 'Чат', 12, 5, { font: F.medium, size: 10, fill: '#3A4048' });
  makeRect(thumb, 'Msg 1', 18, 40, 150, 28, '#FFFFFF', 10);
  makeRect(thumb, 'Msg 2', 110, 78, 150, 28, '#FFE1D8', 10);
  makeRect(thumb, 'Msg 3', 18, 112, 120, 24, '#FFFFFF', 10);
  addText(recent, 'Последний скриншот', 320, 24, { font: F.semibold, size: 15, fill: C.text });
  addText(recent, 'Сегодня, 14:32 · 1440×900', 320, 50, { font: F.mono, size: 11, fill: C.faint });
  addButton(recent, 320, 92, 156, 38, 'Открыть редактор', 'primary', 'arrow');
  addButton(recent, 486, 92, 116, 38, 'Копировать', 'ghost', 'copy');

  // permission card
  const perm = makeFrame(shot.detail, 'Permission card', 28, 458, 672, 80, {
    fill: C.amber,
    fillOpacity: 0.1,
    radius: 14,
    stroke: C.amber,
    strokeOpacity: 0.24,
  });
  addIcon(perm, 'lock', 18, 22, 18, C.amber);
  addText(perm, 'Нет доступа к записи экрана', 46, 16, { font: F.semibold, size: 13, fill: C.text });
  addText(perm, 'Разрешите Omni в Системных настройках → Конфиденциальность → Запись экрана.', 46, 38, {
    font: F.regular,
    size: 11,
    fill: C.muted,
    width: 380,
  });
  addButton(perm, 448, 22, 92, 36, 'Настройки', 'secondary');
  addButton(perm, 548, 22, 106, 36, 'Сбросить', 'ghost');

  // =====================================================================
  // 6. SETTINGS
  // =====================================================================
  const settings = buildMainWindow('04 / Main · Настройки', 1520, 2100, 'dictation');
  detailHeader(settings.detail, 'Настройки', 'Горячие клавиши, диктовка и система');

  addSectionLabel(settings.detail, 'Горячие клавиши', 28, 96);
  const hotkeys = [
    ['Диктовка', '⌥ Space'],
    ['Скриншот области', '⇧⌘2'],
    ['Быстрый буфер', '⇧⌘V'],
  ];
  hotkeys.forEach(([label, key], i) => {
    const y = 126 + i * 52;
    makeRect(settings.detail, 'HK divider ' + i, 28, y + 44, 672, 1, C.hairline, 0, 0.06);
    addText(settings.detail, label, 28, y + 10, { font: F.regular, size: 13, fill: C.text });
    addKeycap(settings.detail, key, 520, y + 6);
    addButton(settings.detail, 620, y + 2, 80, 30, 'Записать', 'secondary');
  });

  addSectionLabel(settings.detail, 'Диктовка', 28, 306);
  const toggles = [
    ['Авто-пунктуация', 'Паузы и финальные знаки', true],
    ['Звуки записи', 'Сигнал старта и остановки', true],
    ['Автовставка в поле', 'После остановки, через ⌘V', true],
  ];
  toggles.forEach(([label, sub, on], i) => {
    const y = 338 + i * 48;
    addText(settings.detail, label, 28, y, { font: F.regular, size: 13, fill: C.text });
    addText(settings.detail, sub, 28, y + 20, { font: F.regular, size: 11, fill: C.faint });
    addToggle(settings.detail, 664, y + 6, on);
  });

  addSectionLabel(settings.detail, 'Система', 28, 496);
  addText(settings.detail, 'Запускать при входе в систему', 28, 528, { font: F.regular, size: 13, fill: C.text });
  addToggle(settings.detail, 664, 532, false);
  addText(settings.detail, 'Omni 1.0 · macOS 26', 28, 562, { font: F.mono, size: 10, fill: C.faint });

  // =====================================================================
  // 7. DICTATION PILL
  // =====================================================================
  const pillBoard = makeFrame(page, '05 / Плашка диктовки', 0, 1100, 960, 460, {
    fill: C.ink,
    radius: 20,
    clip: true,
  });
  addText(pillBoard, 'Плашка диктовки', 40, 32, { font: F.display, size: 20, fill: C.text });
  addText(pillBoard, '320×52 · снизу по центру · стекло', 40, 62, { font: F.mono, size: 11, fill: C.faint });

  function recordPill(parent, y, label, recording, timer) {
    addText(parent, label, 40, y + 16, { font: F.medium, size: 12, fill: C.muted });
    const pill = addGlass(parent, 'Pill / ' + label, 320, y, 320, 52, { radius: 26 });
    if (recording) {
      makeEllipse(pill, 'Record halo', 14, 18, 16, 16, C.signal, 0.2);
      makeEllipse(pill, 'Record dot', 18, 22, 8, 8, C.signal, 1);
      addWaveform(pill, 42, 12, 164, 28, C.signal, true);
    } else {
      makeEllipse(pill, 'Idle dot', 18, 22, 8, 8, C.faint, 0.7);
      addWaveform(pill, 42, 12, 164, 28, C.muted, false, 0.35);
    }
    addText(pill, timer, 220, 18, { font: F.mono, size: 12, fill: recording ? C.text : C.faint });
    const cancel = makeFrame(pill, 'Cancel button', 278, 12, 28, 28, {
      fill: '#FFFFFF',
      fillOpacity: 0.06,
      radius: 14,
      stroke: '#FFFFFF',
      strokeOpacity: 0.12,
    });
    addIcon(cancel, 'x', 7, 7, 14, C.muted);
    return pill;
  }
  recordPill(pillBoard, 140, 'Запись', true, '0:04');
  recordPill(pillBoard, 260, 'Тишина', false, '0:00');

  // =====================================================================
  // 8. SCREENSHOT EDITOR WINDOW
  // =====================================================================
  const editor = makeFrame(page, '06 / Редактор скриншота', 0, 1640, 1180, 800, {
    fill: '#080A0C',
    radius: 18,
    clip: true,
    stroke: C.hairline,
    strokeOpacity: 0.12,
    effects: [
      { type: 'DROP_SHADOW', color: { r: 0, g: 0, b: 0, a: 0.45 }, offset: { x: 0, y: 18 }, radius: 44, spread: 0, visible: true, blendMode: 'NORMAL' },
    ],
  });
  makeRect(editor, 'Editor title bar', 0, 0, 1180, 44, '#0B0D0F');
  addTrafficLights(editor, 18, 16);
  addText(editor, 'Omni — Скриншот', 0, 15, { font: F.medium, size: 12, fill: C.faint, width: 1180, align: 'CENTER' });
  addText(editor, '100%', 1110, 15, { font: F.mono, size: 11, fill: C.faint });
  makeRect(editor, 'Editor title divider', 0, 44, 1180, 1, C.hairline, 0, 0.08);

  // toolbar
  const toolbar = addGlass(editor, 'Toolbar', 24, 60, 1132, 52, { radius: 16, fillOpacity: 0.05 });
  const tools = ['arrow', 'line', 'square', 'circle', 'text', 'pencil', 'highlighter', 'blur', 'redact', 'step'];
  tools.forEach((tool, i) => {
    const x = 12 + i * 40;
    const active = i === 0;
    const b = makeFrame(toolbar, 'Tool / ' + tool, x, 8, 36, 36, {
      fill: active ? C.sky : null,
      fillOpacity: active ? 0.18 : 1,
      radius: 10,
      stroke: active ? C.sky : null,
      strokeOpacity: 0.35,
    });
    if (tool === 'step') {
      addText(b, '1', 0, 9, { font: F.monoMedium, size: 13, fill: active ? C.sky : C.muted, width: 36, align: 'CENTER' });
    } else {
      addIcon(b, tool, 9, 9, 18, active ? C.sky : C.muted);
    }
  });
  makeRect(toolbar, 'Toolbar divider 1', 420, 14, 1, 24, C.hairline, 0, 0.12);
  const swatches = [C.signal, C.sky, C.mint, C.amber, '#FFFFFF'];
  swatches.forEach((c, i) => {
    const s = makeFrame(toolbar, 'Color ' + i, 436 + i * 28, 16, 20, 20, {
      fill: c,
      radius: 10,
      stroke: C.hairline,
      strokeOpacity: i === 0 ? 0.7 : 0.2,
      strokeWeight: i === 0 ? 2 : 1,
    });
  });
  makeRect(toolbar, 'Toolbar divider 2', 566, 14, 1, 24, C.hairline, 0, 0.12);
  const sizeControl = makeFrame(toolbar, 'Size slider', 582, 12, 226, 28, {
    fill: C.raised,
    radius: 8,
    stroke: C.hairline,
    strokeOpacity: 0.12,
  });
  addText(sizeControl, 'Кисть', 10, 7, { font: F.regular, size: 10, fill: C.muted });
  makeRect(sizeControl, 'Slider track', 50, 13, 120, 2, C.hairline, 1, 0.18);
  makeRect(sizeControl, 'Slider fill', 50, 13, 36, 2, C.sky, 1, 1);
  makeEllipse(sizeControl, 'Slider knob', 82, 8, 12, 12, C.sky, 1);
  addText(sizeControl, '3', 0, 7, { font: F.monoMedium, size: 10, fill: C.text, width: 214, align: 'RIGHT' });
  makeRect(toolbar, 'Toolbar divider 3', 820, 14, 1, 24, C.hairline, 0, 0.12);
  const undoBtn = makeFrame(toolbar, 'Undo', 832, 8, 36, 36, {
    fill: C.raised,
    radius: 10,
    stroke: C.hairline,
    strokeOpacity: 0.1,
  });
  addIcon(undoBtn, 'undo', 10, 10, 16, C.muted);
  const redoBtn = makeFrame(toolbar, 'Redo', 872, 8, 36, 36, {
    fill: C.raised,
    radius: 10,
    stroke: C.hairline,
    strokeOpacity: 0.1,
  });
  addIcon(redoBtn, 'redo', 10, 10, 16, C.muted);
  addButton(toolbar, 916, 8, 82, 36, 'OCR', 'secondary', 'eye');
  addButton(toolbar, 1004, 8, 116, 36, 'Сохранить', 'secondary', 'save');

  // canvas
  const canvas = makeFrame(editor, 'Canvas', 24, 128, 1132, 620, {
    fill: '#0E1114',
    radius: 14,
    stroke: C.hairline,
    strokeOpacity: 0.06,
  });
  // mock screenshot (light chat)
  const shotImg = makeFrame(canvas, 'Screenshot image', 156, 30, 820, 560, {
    fill: '#F7F6F2',
    radius: 10,
    clip: true,
    stroke: C.hairline,
    strokeOpacity: 0.1,
    effects: [
      { type: 'DROP_SHADOW', color: { r: 0, g: 0, b: 0, a: 0.35 }, offset: { x: 0, y: 12 }, radius: 30, spread: 0, visible: true, blendMode: 'NORMAL' },
    ],
  });
  makeRect(shotImg, 'Chat top', 0, 0, 820, 48, '#E9E6DF');
  addText(shotImg, 'Чат', 24, 14, { font: F.semibold, size: 15, fill: '#2A2F36' });
  makeEllipse(shotImg, 'Chat avatar', 760, 12, 24, 24, '#C9C4BA', 1);
  // messages
  const bubbles = [
    { x: 40, y: 90, w: 300, h: 44, fill: '#FFFFFF', text: 'Привет! Как продвигается Omni?' },
    { x: 460, y: 160, w: 320, h: 44, fill: '#FFE1D8', text: 'Уже работает диктовка и буфер.' },
    { x: 40, y: 230, w: 340, h: 44, fill: '#FFFFFF', text: 'Покажешь скриншот редактора?' },
    { x: 460, y: 300, w: 300, h: 44, fill: '#FFE1D8', text: 'Сейчас скину.' },
  ];
  bubbles.forEach((b, i) => {
    makeRect(shotImg, 'Bubble ' + i, b.x, b.y, b.w, b.h, b.fill, 12);
    addText(shotImg, b.text, b.x + 16, b.y + 13, { font: F.regular, size: 13, fill: '#2A2F36' });
  });
  // annotations on top
  const ann = makeFrame(canvas, 'Annotations', 0, 0, 1132, 620);
  // rectangle around second bubble
  const rect = makeRect(ann, 'Annotation rect', 156 + 460 - 8, 30 + 160 - 8, 336, 60, null, 8);
  rect.strokes = [solid(C.sky, 1)];
  rect.strokeWeight = 3;
  // arrow to bubble
  const arrow = addIcon(ann, 'arrow', 156 + 620, 30 + 60, 80, C.signal);
  arrow.rotation = 180;
  // step badge
  makeEllipse(ann, 'Step badge', 156 + 420, 30 + 138, 30, 30, C.sky, 1);
  addText(ann, '1', 156 + 420, 30 + 145, { font: F.monoMedium, size: 14, fill: C.ink, width: 30, align: 'CENTER' });
  // text annotation
  addText(ann, 'Проверьте это', 156 + 40, 30 + 330, { font: F.semibold, size: 16, fill: C.signal });
  // blur region
  const blur = makeFrame(ann, 'Annotation blur', 156 + 720, 30 + 290, 150, 60, {
    fill: '#FFFFFF',
    fillOpacity: 0.25,
    radius: 8,
    effects: [{ type: 'BACKGROUND_BLUR', radius: 18, visible: true }],
  });
  // redact bar
  makeRect(ann, 'Annotation redact', 156 + 220, 30 + 250, 110, 18, '#111418', 3);

  // status bar
  addText(editor, '820×560 px · 4 аннотации', 24, 764, { font: F.mono, size: 11, fill: C.faint });
  addText(editor, '⌘Z Отменить · ⇧⌘Z Повторить · Esc Закрыть', 800, 764, {
    font: F.regular,
    size: 11,
    fill: C.faint,
  });

  // =====================================================================
  // 9. CLIPBOARD QUICK PICKER
  // =====================================================================
  const pickerBoard = makeFrame(page, '07 / Быстрый буфер', 1240, 1640, 560, 680, {
    fill: C.ink,
    radius: 20,
    clip: true,
  });
  addText(pickerBoard, 'Быстрый выбор из буфера', 40, 28, { font: F.display, size: 18, fill: C.text });
  addText(pickerBoard, '⇧⌘V · плавающая панель у курсора', 40, 56, { font: F.mono, size: 10, fill: C.faint });
  const picker = addGlass(pickerBoard, 'Picker panel', 40, 90, 480, 550, { radius: 20 });
  const pSearch = makeFrame(picker, 'Search', 16, 16, 448, 36, {
    fill: '#FFFFFF',
    fillOpacity: 0.06,
    radius: 10,
    stroke: '#FFFFFF',
    strokeOpacity: 0.1,
  });
  addIcon(pSearch, 'search', 10, 10, 16, C.muted);
  addText(pSearch, 'Поиск по буферу', 34, 9, { font: F.regular, size: 12, fill: C.faint });
  const pEntries = [
    'Привет, это тест диктовки…',
    'Снимок экрана 1440×900',
    'grok bot, XAUUSD, NVIDIA',
    'https://github.com/cjpais/Handy',
    'Заметка по релизу 1.0',
    'Ок, проверяю на своём Mac',
  ];
  pEntries.forEach((e, i) => {
    const y = 66 + i * 64;
    const row = makeFrame(picker, 'Picker row ' + i, 12, y, 456, 56, {
      fill: i === 0 ? '#FFFFFF' : null,
      fillOpacity: 0.08,
      radius: 12,
      stroke: i === 0 ? '#FFFFFF' : null,
      strokeOpacity: 0.12,
    });
    const tile = makeFrame(row, 'Tile', 10, 12, 32, 32, {
      fill: i === 1 ? C.sky : C.mint,
      fillOpacity: 0.16,
      radius: 9,
    });
    addIcon(tile, i === 1 ? 'camera' : 'text', 8, 8, 16, i === 1 ? C.sky : C.mint);
    addText(row, e, 54, 10, { font: F.medium, size: 12, fill: C.text, width: 340 });
    addText(row, i === 0 ? 'Текст · 14:32' : 'Текст · 13:18', 54, 31, { font: F.mono, size: 10, fill: C.faint });
  });
  addText(picker, '↑↓ выбрать', 20, 514, { font: F.regular, size: 11, fill: C.faint });
  addText(picker, '↵ вставить', 130, 514, { font: F.regular, size: 11, fill: C.faint });
  addText(picker, 'esc закрыть', 244, 514, { font: F.regular, size: 11, fill: C.faint });

  // =====================================================================
  // 10. MENU BAR
  // =====================================================================
  const menuBoard = makeFrame(page, '08 / Меню-бар', 1860, 1640, 400, 520, {
    fill: C.ink,
    radius: 20,
    clip: true,
  });
  addText(menuBoard, 'Меню-бар', 40, 28, { font: F.display, size: 18, fill: C.text });
  addText(menuBoard, 'Статус-иконка waveform', 40, 56, { font: F.mono, size: 10, fill: C.faint });
  // status bar mock
  makeRect(menuBoard, 'Menu bar strip', 40, 88, 320, 28, '#0B0D0F', 6, 0.9);
  addIcon(menuBoard, 'waveform', 56, 94, 16, C.signal);
  addText(menuBoard, 'Omni', 78, 94, { font: F.medium, size: 11, fill: C.text });
  const menu = addGlass(menuBoard, 'Menu panel', 56, 124, 288, 340, { radius: 12 });
  const items = [
    ['Начать диктовку', '⌥Space'],
    ['Последние диктовки', '›'],
    ['Открыть Omni', ''],
    ['Быстрый выбор из буфера', '⇧⌘V'],
    ['Скриншот области', '⇧⌘2'],
    ['Настройки…', '⌘,'],
    ['Выйти', '⌘Q'],
  ];
  items.forEach(([label, key], i) => {
    const y = 10 + i * 44;
    if (i === 2 || i === 5) makeRect(menu, 'Menu divider ' + i, 12, y - 4, 264, 1, C.hairline, 0, 0.08);
    addText(menu, label, 16, y + 10, { font: F.regular, size: 13, fill: i === 6 ? C.danger : C.text });
    if (key) addText(menu, key, 0, y + 10, { font: F.mono, size: 11, fill: C.faint, width: 268, align: 'RIGHT' });
  });

  // =====================================================================
  // 11. PERMISSIONS / EMPTY STATES
  // =====================================================================
  const permsBoard = makeFrame(page, '09 / Разрешения', 2320, 1640, 760, 620, {
    fill: C.ink,
    radius: 20,
    clip: true,
  });
  addText(permsBoard, 'Разрешения', 40, 28, { font: F.display, size: 20, fill: C.text });
  addText(permsBoard, 'Один раз выдать и забыть', 40, 58, { font: F.regular, size: 12, fill: C.muted });

  const permData = [
    ['Микрофон', 'Нужен для записи голоса', 'mic', C.signal, true],
    ['Распознавание речи', 'Apple Speech, на устройстве', 'waveform', C.mint, true],
    ['Запись экрана', 'Скриншоты и область', 'camera', C.sky, false],
    ['Универсальный доступ', 'Автовставка в активное поле', 'keyboard', C.amber, false],
  ];
  permData.forEach(([title, sub, icon, color, granted], i) => {
    const col = i % 2;
    const row = Math.floor(i / 2);
    const card = makeFrame(permsBoard, 'Permission / ' + title, 40 + col * 344, 100 + row * 228, 324, 204, {
      fill: C.panel,
      radius: 16,
      stroke: C.hairline,
      strokeOpacity: 0.08,
    });
    const tile = makeFrame(card, 'Tile', 20, 20, 40, 40, {
      fill: color,
      fillOpacity: 0.16,
      radius: 11,
    });
    addIcon(tile, icon, 11, 11, 18, color);
    addText(card, title, 20, 76, { font: F.semibold, size: 15, fill: C.text });
    addText(card, sub, 20, 100, { font: F.regular, size: 12, fill: C.muted, width: 280 });
    addChip(card, 20, 136, granted ? 'Разрешено' : 'Нужно разрешение', granted, granted ? C.mint : C.amber);
    if (!granted) addButton(card, 20, 166, 120, 28, 'Открыть настройки', 'secondary');
  });

  // ---------- finish ----------
  figma.currentPage.selection = [cover];
  figma.viewport.scrollAndZoomIntoView([cover]);
  figma.notify('Omni: дизайн-система и 10 экранов созданы');
  figma.closePlugin();
})().catch((err) => {
  figma.notify('Ошибка плагина: ' + err.message, { error: true, timeout: 10000 });
  figma.closePlugin();
});

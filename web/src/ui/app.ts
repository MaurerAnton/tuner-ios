// SPDX-License-Identifier: GPL-3.0-only
// app.ts - Complete Tuner PWA UI with Scope, Spectrum, Display, Strobe, Staff, Meter, Signal VU, Settings, and Help

import '../styles.css';
import {
  MeterGeometry,
  ScopeTraceGeometry,
  SignalMeterGeometry,
  SpectrumBinMapping,
  StaffNoteLayoutUtil,
  computeStaffPosition,
  polarPoint,
  resolveStrobeColors,
} from '../core/tunerGeometry';
import {
  BUILTIN_RATIOS,
  NOTE_NAMES,
  adjustmentRatio,
  temperamentName,
} from '../core/temperament';
import {
  INPUT_SOURCE_OPTIONS,
  STROBE_BACKGROUND_ARGB,
  STROBE_COLOUR_NAMES,
  STROBE_FOREGROUND_ARGB,
  THEME_MODE_NAMES,
  TRANSPOSE_OPTIONS,
  ThemeMode,
} from '../core/tunerSettings';
import { OVERSAMPLE, SAMPLES, TunerViewModel } from '../core/tunerViewModel';

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, string> = {},
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'class') node.className = v;
    else node.setAttribute(k, v);
  }
  if (text !== undefined) node.textContent = text;
  return node;
}

function applyTheme(vm: TunerViewModel): void {
  const root = document.documentElement;
  const prefersDark =
    typeof window !== 'undefined' &&
    window.matchMedia &&
    window.matchMedia('(prefers-color-scheme: dark)').matches;
  const mode = vm.preferences.theme;
  let dark = true;
  if (mode === ThemeMode.Light || mode === ThemeMode.White) dark = false;
  else if (mode === ThemeMode.Dark || mode === ThemeMode.Black) dark = true;
  else dark = prefersDark ? true : false;

  root.setAttribute('data-theme', dark ? 'dark' : (mode === ThemeMode.White ? 'white' : 'light'));
  root.style.setProperty('--bg', mode === ThemeMode.Black ? '#000000' : dark ? '#121212' : mode === ThemeMode.White ? '#ffffff' : '#f5f5f5');
  root.style.setProperty('--surface', mode === ThemeMode.Black ? '#0b0b0b' : dark ? '#1e1e1e' : '#ffffff');
  root.style.setProperty('--text', dark ? '#e0e0e0' : '#111111');
  root.style.setProperty('--muted', dark ? '#9e9e9e' : '#555555');
  root.style.setProperty('--border', dark ? '#3a3a3a' : '#d0d0d0');
}

function openModal(
  title: string,
  closeLabel: string,
  buildBody: (body: HTMLElement, close: () => void) => void,
): void {
  const backdrop = el('div', { class: 'modal-backdrop', role: 'dialog', 'aria-modal': 'true' });
  const card = el('div', { class: 'modal-card' });
  const header = el('div', { class: 'modal-header' });
  header.appendChild(el('h2', {}, title));
  const closeBtn = el('button', { class: 'btn', 'data-testid': 'modal-close' }, closeLabel);
  const close = (): void => backdrop.remove();
  closeBtn.addEventListener('click', close);
  header.appendChild(closeBtn);
  const body = el('div', { class: 'modal-body' });
  buildBody(body, close);
  card.append(header, body);
  backdrop.appendChild(card);
  backdrop.addEventListener('click', (e) => {
    if (e.target === backdrop) close();
  });
  document.body.appendChild(backdrop);
}

function drawScope(canvas: HTMLCanvasElement, vm: TunerViewModel): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0a0a0a';
  ctx.fillRect(0, 0, w, h);
  const sync = ScopeTraceGeometry.findSyncIndex(vm.waveformSamples);
  const pts = ScopeTraceGeometry.normalizedPoints(vm.waveformSamples, sync);
  if (pts.length < 2) return;
  ctx.strokeStyle = '#00e676';
  ctx.lineWidth = 2;
  ctx.beginPath();
  for (let i = 0; i < pts.length; i++) {
    const x = pts[i].x * w;
    const y = h / 2 - pts[i].y * (h * 0.44);
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  }
  ctx.stroke();
}

function drawSpectrum(canvas: HTMLCanvasElement, vm: TunerViewModel): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0a0a0a';
  ctx.fillRect(0, 0, w, h);
  const spectrum = vm.spectrum;
  const snap = vm.snapshot;
  const zoom = vm.preferences.zoom;

  ctx.strokeStyle = '#00e676';
  ctx.lineWidth = 1.6;
  ctx.beginPath();
  let started = false;
  for (let i = 1; i < spectrum.length; i++) {
    const val = Math.min(1.0, spectrum[i] / 2.0);
    let xNorm: number;
    if (zoom && snap.nearest > 0 && snap.fps > 0) {
      const bounds = SpectrumBinMapping.zoomBounds(
        snap.lower,
        snap.higher,
        snap.nearest,
        snap.fps,
      );
      xNorm = SpectrumBinMapping.zoomedX(i, bounds.lowerBin, bounds.nearestBin);
    } else {
      xNorm = SpectrumBinMapping.logX(i, spectrum.length);
    }
    if (xNorm < 0 || xNorm > 1) continue;
    const x = xNorm * w;
    const y = h - val * (h - 12) - 2;
    if (!started) {
      ctx.moveTo(x, y);
      started = true;
    } else {
      ctx.lineTo(x, y);
    }
  }
  ctx.stroke();

  // Yellow maxima lines and cents labels
  ctx.fillStyle = '#ffeb3b';
  ctx.font = '11px monospace';
  for (const entry of snap.maxima) {
    if (entry.frequency <= 0 || snap.fps <= 0) continue;
    let xNorm: number;
    if (zoom && snap.nearest > 0) {
      const bounds = SpectrumBinMapping.zoomBounds(
        snap.lower,
        snap.higher,
        snap.nearest,
        snap.fps,
      );
      xNorm = SpectrumBinMapping.zoomedX(entry.frequency / snap.fps, bounds.lowerBin, bounds.nearestBin);
    } else {
      xNorm = SpectrumBinMapping.logX(entry.frequency / snap.fps, spectrum.length);
    }
    if (xNorm < 0 || xNorm > 1) continue;
    const x = xNorm * w;
    ctx.strokeStyle = '#ffeb3b';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.lineTo(x, h);
    ctx.stroke();
    const cents = -12.0 * Math.log2(entry.reference / entry.frequency) * 100.0;
    if (Number.isFinite(cents)) {
      ctx.fillText(`${cents >= 0 ? '+' : ''}${cents.toFixed(0)}`, Math.min(w - 24, Math.max(18, x)), h - 8);
    }
  }
}

function drawStrobe(canvas: HTMLCanvasElement, vm: TunerViewModel, offset: number): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  const presetIdx = vm.preferences.strobeColourPreset;
  const fg =
    presetIdx === 3 ? vm.preferences.customForegroundARGB : STROBE_FOREGROUND_ARGB[presetIdx] ?? STROBE_FOREGROUND_ARGB[0];
  const bg =
    presetIdx === 3 ? vm.preferences.customBackgroundARGB : STROBE_BACKGROUND_ARGB[presetIdx] ?? STROBE_BACKGROUND_ARGB[0];
  const colors = resolveStrobeColors(fg, bg);
  ctx.fillStyle = colors.background;
  ctx.fillRect(0, 0, w, h);

  const bandH = h / 4.0;
  const baseBlock = h / 4.0;
  const multipliers = [1.0, 2.0, 4.0, 8.0];
  const cents = vm.snapshot.cents;
  for (let band = 0; band < 4; band++) {
    const blockW = Math.max(8, baseBlock * multipliers[band]);
    const direction = band % 2 === 0 ? 1 : -1;
    const shift = ((offset * direction * (0.4 + band * 0.25) + cents * 0.2 * direction) % (blockW * 2) + blockW * 2) % (blockW * 2);
    const y0 = band * bandH;
    for (let x = -blockW * 2 + shift; x < w + blockW; x += blockW * 2) {
      ctx.fillStyle = colors.foreground;
      ctx.fillRect(x, y0, Math.min(blockW, w), bandH);
    }
  }
}

function drawStaff(canvas: HTMLCanvasElement, vm: TunerViewModel): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0a0a0a';
  ctx.fillRect(0, 0, w, h);

  // Draw 5 staff lines
  const topY = h * 0.28;
  const spacing = h * 0.11;
  ctx.strokeStyle = '#555555';
  ctx.lineWidth = 1.2;
  for (let i = 0; i < 5; i++) {
    const y = topY + i * spacing;
    ctx.beginPath();
    ctx.moveTo(12, y);
    ctx.lineTo(w - 12, y);
    ctx.stroke();
  }

  // Treble clef indicator on left
  ctx.fillStyle = '#e0e0e0';
  ctx.font = 'bold 26px serif';
  ctx.fillText('𝄞', 16, topY + spacing * 3.6);

  if (vm.snapshot.frequency > 0) {
    const pos = computeStaffPosition(
      vm.snapshot.note,
      vm.preferences.transpose,
      w * 0.62,
      topY + spacing * 2,
      spacing,
      14,
    );
    ctx.fillStyle = '#00e676';
    ctx.beginPath();
    ctx.ellipse(pos.x, pos.y, 9, 6, -0.3, 0, Math.PI * 2);
    ctx.fill();
    const layout = StaffNoteLayoutUtil.compute(vm.snapshot.note, vm.preferences.transpose);
    if (layout.accidentalKind === StaffNoteLayoutUtil.sharp) {
      ctx.fillStyle = '#ffeb3b';
      ctx.font = 'bold 18px serif';
      ctx.fillText('♯', pos.x - 20, pos.y + 6);
    } else if (layout.accidentalKind === StaffNoteLayoutUtil.flat) {
      ctx.fillStyle = '#ffeb3b';
      ctx.font = 'bold 18px serif';
      ctx.fillText('♭', pos.x - 18, pos.y + 6);
    }
  }
}

function drawMeter(canvas: HTMLCanvasElement, vm: TunerViewModel): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0a0a0a';
  ctx.fillRect(0, 0, w, h);

  const cx = w / 2;
  const cy = h * 0.82;
  const r = Math.min(w * 0.42, h * 0.72);
  ctx.strokeStyle = '#444444';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(cx, cy, r, Math.PI, 0, false);
  ctx.stroke();

  // Zero/tuning mark at top
  ctx.strokeStyle = '#00e676';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(cx, cy - r + 4);
  ctx.lineTo(cx, cy - r + 20);
  ctx.stroke();

  const norm = MeterGeometry.normalizedNeedle(vm.snapshot.cents);
  const angle = Math.PI + ((norm + 1.0) / 2.0) * Math.PI;
  const nx = cx + Math.cos(angle) * (r * 0.88);
  const ny = cy + Math.sin(angle) * (r * 0.88);
  ctx.strokeStyle = '#ffeb3b';
  ctx.lineWidth = 3.5;
  ctx.beginPath();
  ctx.moveTo(cx, cy);
  ctx.lineTo(nx, ny);
  ctx.stroke();
}

function drawSignalVU(canvas: HTMLCanvasElement, vm: TunerViewModel): void {
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0a0a0a';
  ctx.fillRect(0, 0, w, h);
  const frac = SignalMeterGeometry.barFraction(vm.snapshot.signalLevel);
  const barH = Math.max(2, frac * (h - 6));
  ctx.fillStyle = frac > 0.7 ? '#ef5350' : frac > 0.4 ? '#ffeb3b' : '#00e676';
  ctx.fillRect(w - 14, h - barH - 2, 10, barH);
}

function createApp(root: HTMLElement): void {
  const vm = new TunerViewModel(window.localStorage);
  vm.setToneFrequency(440.0);
  let strobeOffset = 0;
  let rafId: number | null = null;
  let toastTimer: number | undefined;

  const showToast = (msg: string): void => {
    vm.toastMessage = msg;
    document.querySelector('.toast')?.remove();
    const node = el('div', {
      class: 'toast',
      role: 'status',
      style:
        'position:fixed;bottom:16px;left:50%;transform:translateX(-50%);background:#26a69a;color:#fff;padding:6px 14px;border-radius:999px;font-size:13px;z-index:80;',
    }, msg);
    document.body.appendChild(node);
    if (toastTimer !== undefined) window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => node.remove(), 1800);
  };

  // Continuous lightweight animation loop for canvases
  const tickCanvas = (): void => {
    strobeOffset += 1.5;
    const scopeCanvas = document.getElementById('scope-canvas') as HTMLCanvasElement | null;
    const specCanvas = document.getElementById('spectrum-canvas') as HTMLCanvasElement | null;
    const strobeCanvas = document.getElementById('strobe-canvas') as HTMLCanvasElement | null;
    const staffCanvas = document.getElementById('staff-canvas') as HTMLCanvasElement | null;
    const meterCanvas = document.getElementById('meter-canvas') as HTMLCanvasElement | null;
    const vuCanvas = document.getElementById('vu-canvas') as HTMLCanvasElement | null;
    if (scopeCanvas) drawScope(scopeCanvas, vm);
    if (specCanvas) drawSpectrum(specCanvas, vm);
    if (vm.preferences.strobeEnabled && strobeCanvas) drawStrobe(strobeCanvas, vm, strobeOffset);
    if (staffCanvas) drawStaff(staffCanvas, vm);
    if (meterCanvas) drawMeter(meterCanvas, vm);
    if (vuCanvas) drawSignalVU(vuCanvas, vm);
    rafId = window.requestAnimationFrame(tickCanvas);
  };

  const render = (): void => {
    applyTheme(vm);
    root.innerHTML = '';

    // Top bar
    const bar = el('header', { class: 'top-bar' });
    bar.appendChild(el('h1', {}, 'Tuner'));
    const actions = el('div', { class: 'controls-grid' });

    const startBtn = el(
      'button',
      { class: `btn ${vm.isRunning ? 'active' : 'primary'}`, 'data-testid': 'btn-start-stop' },
      vm.isRunning ? 'Stop' : 'Start Tone',
    );
    startBtn.addEventListener('click', () => {
      if (vm.isRunning) vm.stop();
      else vm.startSynthetic();
      render();
    });
    actions.appendChild(startBtn);

    const copyBtn = el('button', { class: 'btn', 'data-testid': 'btn-copy' }, 'Copy');
    copyBtn.addEventListener('click', () => {
      vm.copyResultsToClipboard();
      showToast(vm.toastMessage ?? 'Data copied to clipboard');
    });
    actions.appendChild(copyBtn);

    const settingsBtn = el('button', { class: 'btn', 'data-testid': 'btn-settings' }, 'Settings');
    settingsBtn.addEventListener('click', () => openSettingsModal(vm, render, showToast));
    actions.appendChild(settingsBtn);

    const helpBtn = el('button', { class: 'btn', 'data-testid': 'btn-help' }, 'Help');
    helpBtn.addEventListener('click', () => openHelpModal());
    actions.appendChild(helpBtn);

    bar.appendChild(actions);
    root.appendChild(bar);

    // Main Display card
    const fmt = vm.getFormattedNote();
    const snap = vm.snapshot;
    const displayCard = el('section', {
      class: 'display-card',
      'data-testid': 'main-display',
      title: 'Tap: toggle lock / Long press: cycle theme',
    });
    displayCard.appendChild(el('div', { class: 'banner', 'data-testid': 'temperament-banner' }, vm.temperamentBannerText()));
    const primaryRow = el('div', { class: 'note-primary', 'data-testid': 'note-primary' });
    primaryRow.innerHTML = `${fmt.primary}<sup>${fmt.accidental}${fmt.octave}</sup>`;
    displayCard.appendChild(primaryRow);
    displayCard.appendChild(
      el(
        'div',
        {
          class: `cents-readout${Math.abs(snap.cents) <= 5 ? '' : ' off'}`,
          'data-testid': 'cents-readout',
        },
        `${snap.cents >= 0 ? '+' : ''}${snap.cents.toFixed(1)}¢`,
      ),
    );
    displayCard.appendChild(
      el(
        'div',
        { class: 'freq-meta', 'data-testid': 'freq-meta' },
        `Freq: ${snap.frequency.toFixed(2)} Hz · Ref: ${snap.nearest.toFixed(2)} Hz · Diff: ${snap.difference >= 0 ? '+' : ''}${snap.difference.toFixed(2)} Hz`,
      ),
    );
    if (vm.preferences.multipleNotes && snap.count > 0) {
      const list = snap.maxima
        .map((m) => `${NOTE_NAMES[m.note % 12]}${Math.floor(m.note / 12)} ${m.frequency.toFixed(1)}Hz`)
        .join(' | ');
      displayCard.appendChild(el('div', { class: 'banner' }, list));
    }
    displayCard.addEventListener('click', () => {
      vm.toggleLock();
      showToast(vm.toastMessage ?? '');
      render();
    });
    root.appendChild(displayCard);

    // Scope canvas
    const scope = el('canvas', {
      id: 'scope-canvas',
      class: 'display-canvas',
      width: '640',
      height: '140',
      'data-testid': 'scope-canvas',
    }) as HTMLCanvasElement;
    root.appendChild(scope);

    // Spectrum canvas
    const spectrum = el('canvas', {
      id: 'spectrum-canvas',
      class: 'display-canvas',
      width: '640',
      height: '140',
      'data-testid': 'spectrum-canvas',
    }) as HTMLCanvasElement;
    root.appendChild(spectrum);

    // Strobe OR Staff
    if (vm.preferences.strobeEnabled) {
      const strobe = el('canvas', {
        id: 'strobe-canvas',
        class: 'strobe-canvas',
        width: '640',
        height: '130',
        'data-testid': 'strobe-canvas',
      }) as HTMLCanvasElement;
      root.appendChild(strobe);
    } else {
      const staff = el('canvas', {
        id: 'staff-canvas',
        class: 'display-canvas',
        width: '640',
        height: '140',
        'data-testid': 'staff-canvas',
      }) as HTMLCanvasElement;
      root.appendChild(staff);
    }

    // Analog Cents Meter
    const meter = el('canvas', {
      id: 'meter-canvas',
      class: 'display-canvas',
      width: '640',
      height: '150',
      'data-testid': 'meter-canvas',
    }) as HTMLCanvasElement;
    root.appendChild(meter);

    // Status & VU row
    const statusRow = el('div', { class: 'status-row', 'data-testid': 'status-bar' });
    statusRow.appendChild(
      el(
        'span',
        { 'data-testid': 'filter-flags' },
        `${vm.preferences.filter ? 'LPF ' : ''}${vm.preferences.fundamentalFilter ? 'Fund ' : ''}${vm.preferences.downsample ? 'Down ' : ''}${vm.preferences.lockDisplay ? 'Locked' : ''}`.trim() || 'No filters',
      ),
    );
    const vuCanvas = el('canvas', {
      id: 'vu-canvas',
      class: 'vu-canvas',
      width: '24',
      height: '20',
      style: 'width:24px;height:20px;border-radius:4px;',
      'data-testid': 'vu-canvas',
    }) as HTMLCanvasElement;
    statusRow.appendChild(vuCanvas);
    statusRow.appendChild(el('span', {}, `${snap.sampleRate} Hz`));
    root.appendChild(statusRow);

    // Tap/long-press control buttons (filter, zoom, strobe, fundamental, downsample, multiple notes, keep screen on)
    const ctrlGrid = el('div', { class: 'controls-grid' });
    const mkToggle = (label: string, id: string, active: boolean, fn: () => void): void => {
      const btn = el('button', { class: `btn${active ? ' active' : ''}`, 'data-testid': id }, label);
      btn.addEventListener('click', () => {
        fn();
        render();
      });
      ctrlGrid.appendChild(btn);
    };
    mkToggle('Filter', 'btn-toggle-filter', vm.preferences.filter, () => vm.toggleFilter());
    mkToggle('Zoom', 'btn-toggle-zoom', vm.preferences.zoom, () => vm.toggleZoom());
    mkToggle('Strobe', 'btn-toggle-strobe', vm.preferences.strobeEnabled, () => vm.toggleStrobeOrStaff());
    mkToggle('Fundamental', 'btn-toggle-fundamental', vm.preferences.fundamentalFilter, () => vm.toggleFundamental());
    mkToggle('Downsample', 'btn-toggle-downsample', vm.preferences.downsample, () => vm.toggleDownsample());
    mkToggle('Multiple Notes', 'btn-toggle-multiple', vm.preferences.multipleNotes, () => vm.toggleMultipleNotes());
    mkToggle('Keep Awake', 'btn-toggle-awake', vm.preferences.keepScreenOn, () => vm.toggleScreen());
    mkToggle(
      `Theme: ${THEME_MODE_NAMES[vm.preferences.theme]}`,
      'btn-cycle-theme',
      false,
      () => {
        vm.cycleTheme();
      },
    );
    root.appendChild(ctrlGrid);

    // Synthetic test tone frequency simulator bar
    const simBar = el('div', { class: 'sim-bar', 'data-testid': 'sim-bar' });
    simBar.appendChild(el('span', { 'data-testid': 'tone-freq-label' }, `${Math.round(vm.tone.frequency)} Hz`));
    const slider = el('input', {
      type: 'range',
      min: '100',
      max: '1500',
      step: '1',
      value: String(Math.round(vm.tone.frequency)),
      'data-testid': 'tone-freq-slider',
      'aria-label': 'Simulate test tone frequency',
    }) as HTMLInputElement;
    slider.addEventListener('input', () => {
      const f = Number(slider.value);
      vm.setToneFrequency(f);
      const lbl = document.querySelector('[data-testid="tone-freq-label"]');
      if (lbl) lbl.textContent = `${f} Hz`;
      updateReadouts(root, vm);
    });
    simBar.appendChild(slider);
    for (const [label, hz] of [
      ['A2 110', 110],
      ['C4 261.6', 261.63],
      ['A4 440', 440],
      ['C5 523.3', 523.25],
      ['A5 880', 880],
    ] as [string, number][]) {
      const b = el('button', { class: 'btn', 'data-testid': `tone-preset-${Math.round(hz)}` }, label);
      b.addEventListener('click', () => {
        vm.setToneFrequency(hz);
        render();
      });
      simBar.appendChild(b);
    }
    root.appendChild(simBar);
    updateReadouts(root, vm);
  };

  const updateReadouts = (host: HTMLElement, model: TunerViewModel): void => {
    const fmt = model.getFormattedNote();
    const snap = model.snapshot;
    const p = host.querySelector('[data-testid="note-primary"]');
    if (p) p.innerHTML = `${fmt.primary}<sup>${fmt.accidental}${fmt.octave}</sup>`;
    const c = host.querySelector('[data-testid="cents-readout"]');
    if (c) {
      c.textContent = `${snap.cents >= 0 ? '+' : ''}${snap.cents.toFixed(1)}¢`;
      c.className = `cents-readout${Math.abs(snap.cents) <= 5 ? '' : ' off'}`;
    }
    const m = host.querySelector('[data-testid="freq-meta"]');
    if (m) {
      m.textContent = `Freq: ${snap.frequency.toFixed(2)} Hz · Ref: ${snap.nearest.toFixed(2)} Hz · Diff: ${snap.difference >= 0 ? '+' : ''}${snap.difference.toFixed(2)} Hz`;
    }
  };

  function openSettingsModal(
    model: TunerViewModel,
    rerender: () => void,
    toast: (msg: string) => void,
  ): void {
    openModal('Settings', 'Done', (body) => {
      const addSection = (title: string): HTMLElement => {
        const s = el('div', { class: 'setting-section' });
        s.appendChild(el('h3', {}, title));
        body.appendChild(s);
        return s;
      };
      const addToggle = (
        parent: HTMLElement,
        label: string,
        id: string,
        get: () => boolean,
        set: (v: boolean) => void,
      ): void => {
        const row = el('label', { class: 'setting-row' });
        row.appendChild(el('span', {}, label));
        const inp = el('input', { type: 'checkbox', 'data-testid': id }) as HTMLInputElement;
        inp.checked = get();
        inp.addEventListener('change', () => {
          set(inp.checked);
          rerender();
        });
        row.appendChild(inp);
        parent.appendChild(row);
      };
      const addSelect = (
        parent: HTMLElement,
        label: string,
        id: string,
        options: { value: string; label: string }[],
        current: string,
        onPick: (v: string) => void,
      ): void => {
        const row = el('label', { class: 'setting-row' });
        row.appendChild(el('span', {}, label));
        const sel = el('select', { 'data-testid': id }) as HTMLSelectElement;
        for (const opt of options) {
          const o = el('option', { value: opt.value }, opt.label) as HTMLOptionElement;
          if (opt.value === current) o.selected = true;
          sel.appendChild(o);
        }
        sel.addEventListener('change', () => {
          onPick(sel.value);
          rerender();
        });
        row.appendChild(sel);
        parent.appendChild(row);
      };

      const tuning = addSection('TUNING');
      addSelect(
        tuning,
        'Temperament',
        'setting-temperament',
        model.temperaments.map((t) => ({ value: String(t.id), label: t.name })),
        String(model.preferences.temperamentIndex),
        (v) => {
          model.updatePreferences((p) => {
            p.temperamentIndex = Number(v);
          });
        },
      );
      addSelect(
        tuning,
        'Key',
        'setting-key',
        NOTE_NAMES.map((name, i) => ({ value: String(i), label: name })),
        String(model.preferences.keyIndex),
        (v) => {
          model.updatePreferences((p) => {
            p.keyIndex = Number(v);
          });
        },
      );
      addSelect(
        tuning,
        'Transpose',
        'setting-transpose',
        TRANSPOSE_OPTIONS.map((t) => ({ value: String(t.offset), label: t.label })),
        String(model.preferences.transpose),
        (v) => {
          model.updatePreferences((p) => {
            p.transpose = Number(v);
          });
        },
      );
      addSelect(
        tuning,
        'Reference A4 (Hz)',
        'setting-ref-frequency',
        [415, 430, 432, 435, 440, 442, 444, 448, 466].map((hz) => ({
          value: String(hz),
          label: `${hz} Hz`,
        })),
        String(Math.round(model.preferences.referenceFrequency)),
        (v) => {
          model.updatePreferences((p) => {
            p.referenceFrequency = Number(v);
          });
        },
      );

      const display = addSection('DISPLAY & THEME');
      addToggle(display, 'Strobe display', 'setting-strobe', () => model.preferences.strobeEnabled, (v) =>
        model.updatePreferences((p) => {
          p.strobeEnabled = v;
        }),
      );
      addSelect(
        display,
        'Strobe colours',
        'setting-strobe-colour',
        STROBE_COLOUR_NAMES.map((l, i) => ({ value: String(i), label: l })),
        String(model.preferences.strobeColourPreset),
        (v) =>
          model.updatePreferences((p) => {
            p.strobeColourPreset = Number(v);
          }),
      );
      addToggle(display, 'Keep screen on', 'setting-keep-screen-on', () => model.preferences.keepScreenOn, (v) =>
        model.updatePreferences((p) => {
          p.keepScreenOn = v;
        }),
      );
      addToggle(display, 'Solfa notation', 'setting-solfa', () => model.preferences.solfa, (v) =>
        model.updatePreferences((p) => {
          p.solfa = v;
        }),
      );
      addToggle(display, 'Bach notation (B/H)', 'setting-bach', () => model.preferences.bach, (v) =>
        model.updatePreferences((p) => {
          p.bach = v;
        }),
      );
      addToggle(display, 'Multiple notes', 'setting-multiple-notes', () => model.preferences.multipleNotes, (v) =>
        model.updatePreferences((p) => {
          p.multipleNotes = v;
        }),
      );
      addSelect(
        display,
        'Theme',
        'setting-theme',
        THEME_MODE_NAMES.map((l, i) => ({ value: String(i), label: l })),
        String(model.preferences.theme),
        (v) =>
          model.updatePreferences((p) => {
            p.theme = Number(v);
          }),
      );

      const audio = addSection('AUDIO & FILTERS');
      addSelect(
        audio,
        'Input source',
        'setting-input-source',
        INPUT_SOURCE_OPTIONS.map((o) => ({ value: String(o.value), label: o.label })),
        String(model.preferences.inputSource),
        (v) =>
          model.updatePreferences((p) => {
            p.inputSource = Number(v);
          }),
      );
      addToggle(audio, 'Low-pass audio filter', 'setting-filter', () => model.preferences.filter, (v) =>
        model.updatePreferences((p) => {
          p.filter = v;
        }),
      );
      addToggle(audio, 'Downsample', 'setting-downsample', () => model.preferences.downsample, (v) =>
        model.updatePreferences((p) => {
          p.downsample = v;
        }),
      );
      addToggle(audio, 'Fundamental filter', 'setting-fundamental', () => model.preferences.fundamentalFilter, (v) =>
        model.updatePreferences((p) => {
          p.fundamentalFilter = v;
        }),
      );
      addToggle(audio, 'Note & octave filters', 'setting-note-filters', () => model.preferences.useNoteFilters, (v) =>
        model.updatePreferences((p) => {
          p.useNoteFilters = v;
        }),
      );

      const custom = addSection('CUSTOM TEMPERAMENTS (.properties)');
      const ta = el('textarea', {
        rows: '3',
        'data-testid': 'setting-custom-temperaments',
        placeholder: 'Custom: 1.0, 1.0594, ...',
      }) as HTMLTextAreaElement;
      ta.value = model.preferences.customTemperamentsProps;
      const applyBtn = el('button', { class: 'btn primary', 'data-testid': 'btn-apply-custom-temp' }, 'Load Custom Temperaments');
      applyBtn.addEventListener('click', () => {
        model.updatePreferences((p) => {
          p.customTemperamentsProps = ta.value;
        });
        model.reloadTemperaments();
        toast(`Loaded ${model.temperaments.length} temperaments`);
        rerender();
      });
      custom.append(ta, applyBtn);
    });
  }

  function openHelpModal(): void {
    openModal('Help & About Tuner', 'Close', (body) => {
      body.appendChild(el('strong', {}, 'Tuner Web PWA v1.0.0 (GNU GPLv3)'));
      body.appendChild(
        el(
          'p',
          {},
          'High-precision chromatic instrument tuner ported from Bill Farmer’s Tuner. Features a 16,384-point double-precision FFT with 16x oversample phase-difference pitch refinement, 32 historical temperaments, custom .properties loading, scope, log/zoomed spectrum, strobe bands, musical staff, analog cents meter, and A4 reference calibration.',
        ),
      );
    });
  }

  render();
  rafId = window.requestAnimationFrame(tickCanvas);
  void rafId;
  void SAMPLES;
  void OVERSAMPLE;
  void adjustmentRatio;
  void BUILTIN_RATIOS;
  void temperamentName;
  void polarPoint;
}

const mount = document.getElementById('app');
if (mount) createApp(mount);

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    void navigator.serviceWorker.register('./sw.js').catch(() => {});
  });
}

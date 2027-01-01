// SPDX-License-Identifier: GPL-3.0-only
// tunerSettings.ts - TunerPreferences, ThemeMode, StrobeColourPreset, Transpose/Input options & store

export enum ThemeMode {
  Light = 0,
  Dark = 1,
  System = 2,
  White = 3,
  Black = 4,
}

export const THEME_MODE_NAMES = ['Light', 'Dark', 'System', 'White', 'Black'];

export enum StrobeColourPreset {
  Blue = 0,
  Olive = 1,
  Magenta = 2,
  Custom = 3,
}

export const STROBE_COLOUR_NAMES = [
  'Blue/Cyan (default)',
  'Olive/Aquamarine',
  'Magenta/Yellow',
  'Custom',
];

export const STROBE_FOREGROUND_ARGB = [0xbf0000ff, 0xbf6f6f00, 0xbfff00ff, 0xbf0000ff];
export const STROBE_BACKGROUND_ARGB = [0xbf00ffff, 0xbfbfffbf, 0xbfffff00, 0xbf0000ff];

export interface TransposeOption {
  offset: number;
  label: string;
}

export const TRANSPOSE_OPTIONS: TransposeOption[] = [
  { offset: 6, label: '+6[Key:F♯]' },
  { offset: 5, label: '+5[Key:F]' },
  { offset: 4, label: '+4[Key:E]' },
  { offset: 3, label: '+3[Key:E♭]' },
  { offset: 2, label: '+2[Key:D]' },
  { offset: 1, label: '+1[Key:C♯]' },
  { offset: 0, label: '+0[Key:C]' },
  { offset: -1, label: '-1[Key:B]' },
  { offset: -2, label: '-2[Key:B♭]' },
  { offset: -3, label: '-3[Key:A]' },
  { offset: -4, label: '-4[Key:A♭]' },
  { offset: -5, label: '-5[Key:G]' },
  { offset: -6, label: '-6[Key:F♭]' },
];

export interface InputSourceOption {
  value: number;
  label: string;
}

export const INPUT_SOURCE_OPTIONS: InputSourceOption[] = [
  { value: 0, label: 'Default audio source' },
  { value: 1, label: 'Microphone audio source' },
  { value: 5, label: 'Microphone audio source with same orientation as camera if available' },
  { value: 9, label: 'Microphone audio source tuned for unprocessed (raw) sound' },
];

export interface TunerPreferences {
  inputSource: number;
  filter: boolean;
  downsample: boolean;
  keepScreenOn: boolean;
  zoom: boolean;
  solfa: boolean;
  bach: boolean;
  multipleNotes: boolean;
  fundamentalFilter: boolean;
  useNoteFilters: boolean;
  noteFilter: boolean[];
  octaveFilter: boolean[];
  strobeEnabled: boolean;
  strobeColourPreset: number;
  customForegroundARGB: number;
  customBackgroundARGB: number;
  referenceFrequency: number;
  transpose: number;
  temperamentIndex: number;
  keyIndex: number;
  theme: number;
  customTemperamentsProps: string;
  lockDisplay: boolean;
}

export const MIN_REFERENCE_FREQUENCY = 400.0;
export const MAX_REFERENCE_FREQUENCY = 500.0;
export const DEFAULT_REFERENCE_FREQUENCY = 440.0;

export function defaultPreferences(): TunerPreferences {
  return {
    inputSource: 0,
    filter: false,
    downsample: false,
    keepScreenOn: false,
    zoom: true,
    solfa: false,
    bach: false,
    multipleNotes: false,
    fundamentalFilter: false,
    useNoteFilters: false,
    noteFilter: new Array<boolean>(12).fill(true),
    octaveFilter: new Array<boolean>(9).fill(true),
    strobeEnabled: false,
    strobeColourPreset: 0,
    customForegroundARGB: 0xbfff0000,
    customBackgroundARGB: 0xbf0000ff,
    referenceFrequency: DEFAULT_REFERENCE_FREQUENCY,
    transpose: 0,
    temperamentIndex: 8,
    keyIndex: 0,
    theme: ThemeMode.System,
    customTemperamentsProps: '',
    lockDisplay: false,
  };
}

export function effectiveKeyIndex(prefs: TunerPreferences): number {
  return prefs.temperamentIndex === 8 ? 0 : prefs.keyIndex;
}

export function isEqualTemperament(prefs: TunerPreferences): boolean {
  return prefs.temperamentIndex === 8;
}

export class TunerPreferencesStore {
  private readonly storage: Storage;
  private readonly key = 'tuner.preferences.v1';

  constructor(storage: Storage) {
    this.storage = storage;
  }

  load(): TunerPreferences {
    const def = defaultPreferences();
    const raw = this.storage.getItem(this.key);
    if (!raw) return def;
    try {
      const parsed = JSON.parse(raw) as Partial<TunerPreferences>;
      return {
        ...def,
        ...parsed,
        noteFilter:
          Array.isArray(parsed.noteFilter) && parsed.noteFilter.length === 12
            ? parsed.noteFilter.map(Boolean)
            : def.noteFilter,
        octaveFilter:
          Array.isArray(parsed.octaveFilter) && parsed.octaveFilter.length === 9
            ? parsed.octaveFilter.map(Boolean)
            : def.octaveFilter,
      };
    } catch {
      return def;
    }
  }

  save(prefs: TunerPreferences): void {
    this.storage.setItem(this.key, JSON.stringify(prefs));
  }
}

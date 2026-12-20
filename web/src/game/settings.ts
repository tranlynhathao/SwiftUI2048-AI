// Preferences that survive a reload.

export type Speed = "slow" | "normal" | "fast" | "turbo";
export const SPEEDS: readonly Speed[] = ["slow", "normal", "fast", "turbo"];
export const SPEED_LABEL: Record<Speed, string> = { slow: "Slow", normal: "Normal", fast: "Fast", turbo: "Turbo" };
/** Pause between AI moves. Turbo yields one frame per move so the board still paints. */
export const SPEED_DELAY_MS: Record<Speed, number> = { slow: 600, normal: 250, fast: 90, turbo: 0 };

export interface Settings {
  speed: Speed;
  depth: 1 | 2 | 3;
  showAnalysis: boolean;
  /** Single-key shortcuts (Space, S, H, N, +, -). Arrow keys always work. */
  letterShortcuts: boolean;
}

const KEY = "2048ai.settings.v1";
const DEFAULTS: Settings = { speed: "normal", depth: 1, showAnalysis: true, letterShortcuts: true };

export function loadSettings(): Settings {
  try {
    const s = { ...DEFAULTS, ...(JSON.parse(localStorage.getItem(KEY) ?? "{}") as Partial<Settings>) };
    if (!SPEEDS.includes(s.speed)) s.speed = DEFAULTS.speed;
    if (![1, 2, 3].includes(s.depth)) s.depth = DEFAULTS.depth;
    return s;
  } catch {
    return { ...DEFAULTS };
  }
}

export function saveSettings(s: Settings): void {
  try {
    localStorage.setItem(KEY, JSON.stringify(s));
  } catch {
    /* ignore: settings simply will not persist */
  }
}

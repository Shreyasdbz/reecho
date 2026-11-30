// Normalized loudness from local spoken readings, fitted to the visual demos.
export const shortcutListeningMs = 1400;

export const demoPhrases = {
  code: {
    listeningMs: 1850,
    levels: [
      47, 23, 86, 87, 49, 86, 77, 25, 89, 80, 79, 99, 92, 92, 99, 69,
      23, 93, 100, 43, 84, 90, 73, 32, 77, 84, 78, 66, 46, 4, 0, 0,
      79, 99, 47, 72, 82, 17, 79, 28, 60, 88, 88, 80, 45, 65, 87, 24,
      34, 87, 95, 92, 30, 28, 89, 98, 58, 19, 81, 84, 44, 81, 75, 50,
      0,
    ],
  },
  review: {
    listeningMs: 2150,
    levels: [
      66, 86, 52, 97, 97, 61, 52, 90, 54, 86, 88, 87, 32, 82, 46, 30,
      71, 28, 90, 72, 73, 72, 74, 83, 31, 95, 99, 93, 89, 78, 70, 62,
      25, 0, 0, 83, 85, 66, 91, 43, 95, 67, 26, 83, 78, 54, 99, 92,
      64, 81, 86, 48, 93, 86, 47, 100, 57, 77, 72, 98, 82, 70, 39, 30,
      0,
    ],
  },
  prompt: {
    listeningMs: 2150,
    levels: [
      68, 93, 64, 79, 63, 78, 50, 94, 59, 85, 86, 80, 90, 80, 76, 59,
      85, 43, 67, 91, 82, 94, 50, 83, 52, 83, 99, 96, 90, 36, 68, 87,
      26, 78, 76, 50, 33, 5, 1, 0, 19, 95, 83, 9, 95, 92, 92, 48,
      85, 82, 42, 93, 74, 38, 70, 97, 66, 76, 59, 100, 88, 81, 72, 47,
      0,
    ],
  },
  document: {
    listeningMs: 1650,
    levels: [
      24, 94, 100, 52, 7, 40, 78, 20, 14, 77, 87, 78, 48, 74, 80, 26,
      50, 78, 35, 83, 80, 39, 91, 89, 85, 74, 63, 49, 16, 0, 0, 0,
      0, 72, 73, 36, 100, 90, 86, 65, 26, 49, 11, 76, 74, 46, 86, 88,
      85, 71, 18, 36, 88, 84, 61, 15, 55, 85, 83, 78, 64, 44, 14, 6,
      0,
    ],
  },
};

export type DemoPhrase = keyof typeof demoPhrases;

export function interpolateLevel(levels: readonly number[], progress: number) {
  const position = Math.max(0, Math.min(1, progress)) * (levels.length - 1);
  const index = Math.floor(position);
  return (levels[index] + (levels[Math.min(index + 1, levels.length - 1)] - levels[index]) * (position - index)) / 100;
}

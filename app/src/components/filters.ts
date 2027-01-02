// كل فلتر مصفوفة ألوان 4×5
const mix = (saturation: number, contrast = 1, light = 0, red = 0, green = 0, blue = 0) => {
  const r = 0.2126 * (1 - saturation);
  const g = 0.7152 * (1 - saturation);
  const b = 0.0722 * (1 - saturation);
  const shift = (1 - contrast) / 2 + light;
  const c = contrast;
  return [
    c * (r + saturation), c * g, c * b, 0, shift + red,
    c * r, c * (g + saturation), c * b, 0, shift + green,
    c * r, c * g, c * (b + saturation), 0, shift + blue,
    0, 0, 0, 1, 0,
  ];
};

export const filters: [string, number[]][] = [
  ['أصلي', mix(1)],
  ['ساطع', mix(1.05, 1.05, 0.08)],
  ['حيوي', mix(1.45, 1.12)],
  ['دافئ', mix(1.1, 1, 0, 0.08, 0.02, -0.06)],
  ['بارد', mix(1.05, 1, 0, -0.06, 0, 0.09)],
  ['ريفو', mix(0.95, 1.08, -0.01, 0.05, -0.03, 0.12)],
  ['ناعم', mix(0.8, 0.85, 0.05)],
  ['أبيض وأسود', mix(0, 1.1)],
  ['قديم', mix(0.25, 0.92, 0.02, 0.1, 0.04, -0.08)],
];

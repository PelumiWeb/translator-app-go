// The Shinar mark: ten bricks, in the order they are laid.
// 0-4 are the first voice (top half), 5-9 the second (bottom half).
// Drawn on a 1024 x 1024 grid. Fill and stroke are the same colour,
// strokeWidth 18, strokeLinejoin "round" (that is what rounds the corners).
export const MARK_VIEWBOX = '0 0 1024 1024'; // centred, use for the icon and the splash
export const MARK_VIEWBOX_TIGHT = '248 65 528 894'; // cropped, use for the in-app logo
export const MARK_STROKE_WIDTH = 18;

export const MARK_BRICKS = [
  'M632.5 114.1A249 249 0 0 1 748.6 254.5L613.9 288A111 111 0 0 0 574.3 240.1Z',
  'M417.7 101.5A249 249 0 0 1 599.8 99L541.6 225A111 111 0 0 0 479.4 225.9Z',
  'M273.3 261.1A249 249 0 0 1 385.5 117.6L447.2 241.9A111 111 0 0 0 408.9 290.9Z',
  'M307.2 473.6A249 249 0 0 1 265.6 296.3L401.2 326.1A111 111 0 0 0 415.4 386.6Z',
  'M494 580.3A249 249 0 0 1 329.7 501.6L437.9 414.7A111 111 0 0 0 494 441.5Z',
  'M530 443.7A249 249 0 0 1 694.3 522.4L586.1 609.3A111 111 0 0 0 530 582.5Z',
  'M716.8 550.4A249 249 0 0 1 758.4 727.7L622.8 697.9A111 111 0 0 0 608.6 637.4Z',
  'M750.7 762.9A249 249 0 0 1 638.5 906.4L576.8 782.1A111 111 0 0 0 615.1 733.1Z',
  'M606.3 922.5A249 249 0 0 1 424.2 925L482.4 799A111 111 0 0 0 544.6 798.1Z',
  'M391.5 909.9A249 249 0 0 1 275.4 769.5L410.1 736A111 111 0 0 0 449.7 783.9Z',
] as const;

export const MARK_COLORS = {
  onGold: { first: '#1A4BB0', second: '#0D2A6B' }, // app icon
  onCobalt: { first: '#F2B23A', second: '#FFFFFF' }, // splash, headers
  onLight: { first: '#1A4BB0', second: '#0D2A6B' }, // white or surface grounds
  onDark: { first: '#F2B23A', second: '#FCE7B5' }, // dark app icon
} as const;

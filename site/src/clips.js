// What happens when in each recording, in seconds, so the 3D Mac's trackpad and keys play along with its screen.
// path: where the finger is on the trackpad, 0 to 1 from the top left. taps: [time, fingers].
const at = (w, h, x0, y0, list) => list.map(([t, x, y]) => [t, (x - x0) / w, (y - y0) / h]);

export const CLIPS = {
  taps: {
    file: 'media/taps', poster: 'media/taps-poster.jpg',
    path: at(150, 130, 15, 52, [[0, 134, 153], [.25, 134, 153], [.6, 122, 105], [.85, 117, 84], [1.6, 117, 84], [2, 93, 121], [2.2, 82, 136], [3.4, 82, 136], [3.8, 122, 123], [4, 134, 118], [5.1, 134, 118], [5.6, 79, 108], [5.9, 46, 100], [6.6, 46, 100], [7, 75, 115], [7.4, 109, 132], [7.6, 116, 135], [7.9, 116, 135], [8.4, 141, 158], [9.4, 141, 158], [9.7, 105, 120], [10, 65, 83], [11, 65, 83], [11.4, 102, 121], [11.7, 128, 148], [12.4, 134, 153]]),
    taps: [[1, 1], [2.4, 1], [2.62, 1], [4.2, 2], [6.05, 1], [6.35, 1], [7.66, 1], [10.15, 1]], hold: [[6.35, 7.66]],
  },
  cut: { file: 'media/cut-paste-v4', poster: 'media/cut-paste-v4-poster.jpg', keys: [[1, 2, 'cmd x'], [3, 3.9, 'cmd v'], [5.2, 6.1, 'cmd x'], [8.6, 9.5, 'cmd v']] },
  menu: {
    file: 'media/right-click-v4', poster: 'media/right-click-v4-poster.jpg',
    path: at(257, 160, 0, 0, [[0, 107, 128], [.4, 115, 64], [.6, 127, 40], [1.6, 127, 40], [2.2, 140, 82], [2.8, 142, 86], [3.4, 204, 108], [5, 204, 108], [5.7, 116, 60], [6.4, 116, 60], [7.2, 115, 108], [7.9, 118, 130], [9.6, 130, 131], [11, 128, 130]]),
    taps: [[.95, 2], [3.75, 1], [5.9, 2], [9.5, 1]],
  },
  path: {
    file: 'media/go-to-path', poster: 'media/go-to-path-poster.jpg', path: [[0, .82, .3], [1.2, .82, .3]], taps: [[.45, 1]],
    keys: [[1.6, 2.4, 'cmd v'], [2.8, 3.7, 'return'], [4.6, 5.5, 'cmd g'], [7, 7.7, 'right'], [7.8, 9.1, 'down'], [9.4, 10.2, 'return']],
  },
};

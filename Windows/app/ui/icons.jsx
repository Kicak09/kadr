// Thin drawings in one style, 24 × 24
const PATHS = {
  pen: 'M12 3l5 9-3.500 6h-3L7 12zM12 3v9M9 21h6', pencil: 'M4 20l1-5L16 4l4 4L9 19zM13.500 6.500l4 4', highlighter: 'M9 14l-3 4h6l1-1M9 14l8-10 4 3-8 10zM3 21h18', eraser: 'M8 20 3.500 15.500 14 5l6 6-9 9zM8.500 10.500l6 6M11 20h10',
  windows: 'M3 4h18v16H3zM9 4v10M15 4v10M3 14h18', restore: 'M4 5v5h5M4.500 10a8 8 0 1 1-.5 4',
  stop: 'M6 6h12v12H6z', up: 'M6 15l6-6 6 6', previous: 'M15 6l-6 6 6 6', next: 'M9 6l6 6-6 6',
  projects: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z',
  format: 'M3 5h18v14H3zM3 9h18M9 9v10', undo: 'M8 5 4 9l4 4M4 9h10a5 5 0 0 1 0 10h-3', redo: 'M16 5l4 4-4 4M20 9H10a5 5 0 0 0 0 10h3',
  add: 'M12 5v14M5 12h14', graphic: 'M14 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v6a2 2 0 0 0 2 2h2M10 10h8a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2h-6a2 2 0 0 1-2-2z',
  text: 'M3 18 8 6l5 12M4.7 14h6.6M20 11v7M20 14.5a3 3 0 1 1-6 0 3 3 0 0 1 6 0z', sound: 'M9 18V6l10-2v11M9 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0zM19 15a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0z',
  crop: 'M7 2v15h15M2 7h15v15', split: 'M6 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM8.5 7.5 20 18M8.5 16.5 20 6', before: 'M4 12h12M11 7l5 5-5 5M20 5v14', after: 'M20 12H8M13 7l-5 5 5 5M4 5v14',
  trash: 'M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5', copy: 'M9 9h11v11H9zM5 15H4V4h11v1', paste: 'M8 5H5v16h14V5h-3M9 3h6v4H9z', marker: 'M7 4h10v16l-5-4-5 4z',
  first: 'M6 5v14M19 5 9 12l10 7z', back: 'M18 5 8 12l10 7zM5 5v14', forward: 'M6 5l10 7-10 7zM19 5v14', last: 'M18 5v14M5 5l10 7-10 7z', play: 'M7 4l13 8-13 8z', pause: 'M8 5v14M16 5v14',
  zoomIn: 'M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13zM15.5 15.5 21 21M7.5 10.5h6M10.5 7.5v6', zoomOut: 'M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13zM15.5 15.5 21 21M7.5 10.5h6', fit: 'M3 5h18v14H3zM7 12h10M9 10l-2 2 2 2M15 10l2 2-2 2',
  large: 'M4 9V4h5M20 15v5h-5M4 4l7 7M20 20l-7-7', search: 'M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13zM15.5 15.5 21 21', captions: 'M4 5h16v11H10l-4 4v-4H4zM8 9h8M8 12h5', effects: 'M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z',
  overlays: 'M8 8h12v12H8zM16 8V4H4v12h4', video: 'M4 4h16v16H4zM8 4v16M16 4v16M4 9h4M4 15h4M16 9h4M16 15h4', voice: 'M4 10v4M8 7v10M12 4v16M16 8v8M20 10v4', narration: 'M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3zM6 11a6 6 0 0 0 12 0M12 17v4',
  music: 'M9 18V6l10-2v11M9 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0zM19 15a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0z', ambient: 'M5 19C5 9 11 5 20 4c0 9-4 15-12 14M5 19l7-8', sfx: 'M4 10v4h4l5 4V6l-5 4zM16 9a4 4 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11',
  close: 'M6 6l12 12M18 6 6 18', down: 'M6 9l6 6 6-6', star: 'M12 4l2.5 5.200 5.5.7-4 3.900 1 5.700-5-2.800-5 2.800 1-5.700-4-3.900 5.5-.7z', eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
  mute: 'M4 10v4h4l5 4V6l-5 4zM17 9l5 6M22 9l-5 6', lock: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3', open: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 6.700-1.5', file: 'M6 3h8l4 4v14H6zM14 3v4h4', folder: 'M3 6h6l2 2h10v11H3z', check: 'M5 12l5 5L20 7', turn: 'M19 12a7 7 0 1 1-2-5M19 3v5h-5', mirror: 'M12 3v18M9 7 4 17h5zM15 7l5 10h-5z', update: 'M12 4v11M7 10l5 5 5-5M5 20h14', more: 'M12 3a9 9 0 1 0 .01 0M9.500 9.500a2.500 2.500 0 1 1 3.700 2.200c-.8.450-1.200 1-1.200 1.900M12 16.700h.01',
};
export function Icon({ name, size = 22, isFilled = false }) {
  return <svg class="icon" width={size} height={size} viewBox="0 0 24 24" fill={isFilled ? 'currentColor' : 'none'} stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d={PATHS[name]} /></svg>;
}

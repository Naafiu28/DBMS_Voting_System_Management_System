// The pictures on the ballot papers, drawn for one-colour printing.

const DRAWINGS = {
  pencil: '<path d="M45 6l13 13-34 34-17 5 5-17z"/><path class="cut" d="M39 12l13 13M12 41l11 11M45 19L20 44"/><path d="M7 58l6-2-4-4z"/>',
  plane: '<path d="M4 31L60 6 47 55 29 42z"/><path class="cut" d="M60 6L24 38l5 4M24 38v17l9-10"/><path d="M24 38v18l9-11z"/>',
  key: '<path fill-rule="evenodd" d="M20 8a14 14 0 1 0 9.4 24.4L52 55h7v-9h-6v-7h-7l-9.600-9.600A14 14 0 0 0 20 8zm-2.500 6.500a5 5 0 1 1 0 10 5 5 0 0 1 0-10z"/>',
  headphones: '<path class="bold" d="M11 40V32a21 21 0 0 1 42 0v8"/><rect x="5" y="34" width="14" height="23" rx="5"/><rect x="45" y="34" width="14" height="23" rx="5"/><path class="cut" d="M15 39v13M49 39v13"/>',
  bulb: '<path d="M32 5a19 19 0 0 0-11 34.500c2.600 1.900 3 4 3 6.500h16c0-2.500.4-4.600 3-6.500A19 19 0 0 0 32 5z"/><path d="M24 49h16v4H24zM26 56h12l-3 4h-6z"/><path class="cut" d="M25 24l4 6 3-6 3 6 4-6M29 30v16M35 30v16"/>',
  glasses: '<path class="bold" d="M4 26l6-9h5M60 26l-6-9h-5M27 31c2-4 8-4 10 0"/><path fill-rule="evenodd" d="M15 21a12.500 12.500 0 1 0 0 25 12.500 12.500 0 0 0 0-25zm0 5a7.500 7.500 0 1 1 0 15 7.500 7.500 0 0 1 0-15zM49 21a12.500 12.500 0 1 0 0 25 12.500 12.500 0 0 0 0-25zm0 5a7.500 7.500 0 1 1 0 15 7.500 7.500 0 0 1 0-15z"/><path class="thin" d="M11 35l6-6M45 35l6-6"/>',
  bell: '<path d="M32 4a4 4 0 0 1 4 4c8 2 13 9 13 18 0 12 3 16 8 20v4H7v-4c5-4 8-8 8-20 0-9 5-16 13-18a4 4 0 0 1 4-4z"/><path d="M25 53h14a7 7 0 0 1-14 0z"/><path class="cut" d="M14 43h36M23 19c-2 3-2.500 6-2.500 10"/>',
  cup: '<path class="bold" d="M47 27h4a7 7 0 0 1 0 14h-6"/><path d="M8 22h40v13c0 8-6 14-14 14H22c-8 0-14-6-14-14z"/><path d="M3 53h52c-2 4-6 6-10 6H13c-4 0-8-2-10-6z"/><path class="cut" d="M14 28v8c0 3 2 6 5 7"/><path class="thin" d="M20 17c-4-4 3-6 0-11M29 17c-4-4 3-6 0-11M38 17c-4-4 3-6 0-11"/>',
  camera: '<path d="M22 10h20l4 8h10a5 5 0 0 1 5 5v27a5 5 0 0 1-5 5H8a5 5 0 0 1-5-5V23a5 5 0 0 1 5-5h10z"/><circle class="hole" cx="32" cy="36" r="13"/><circle cx="32" cy="36" r="9.500"/><path class="cut" d="M26.500 35a5.500 5.500 0 0 1 5-5M49 25h6"/>',
  backpack: '<path class="bold" d="M25 11V9a5 5 0 0 1 5-5h4a5 5 0 0 1 5 5v2"/><path d="M32 9c12 0 19 8 19 20v26a5 5 0 0 1-5 5H18a5 5 0 0 1-5-5V29C13 17 20 9 32 9z"/><path d="M4 38a4 4 0 0 1 6-3.500V54H8a4 4 0 0 1-4-4zM60 38a4 4 0 0 0-6-3.500V54h2a4 4 0 0 0 4-4z"/><path class="cut" d="M20 36h24v17H20zM20 42h24M29 42v5M23 25h18"/>',
  none: '<circle class="bold" cx="32" cy="32" r="22"/><path class="bold" d="M17 47l30-30"/>',
};

export function symbol(code, name = '') {
  return `<svg class="symbol" viewBox="0 0 64 64" ${name ? `role="img" aria-label="${name}"` : 'aria-hidden="true"'}>${DRAWINGS[code] ?? DRAWINGS.none}</svg>`;
}

// The seal a voter's rubber stamp leaves: an eight-petalled alpona flower.
export const SEAL = `<svg class="seal" viewBox="0 0 100 100" aria-hidden="true"><g filter="url(#ink)">
<circle cx="50" cy="50" r="44" fill="none" stroke="currentColor" stroke-width="5"/>
${Array.from({ length: 8 }, (_, i) => `<path transform="rotate(${i * 45} 50 50)" fill="currentColor" d="M50 43c-7-9-7-17 0-29 7 12 7 20 0 29z"/>`).join('')}
${Array.from({ length: 8 }, (_, i) => `<circle transform="rotate(${i * 45 + 22.5} 50 50)" cx="50" cy="17" r="3" fill="currentColor"/>`).join('')}
<circle cx="50" cy="50" r="5" fill="currentColor"/></g></svg>`;

export const INK = `<svg width="0" height="0" class="hidden" aria-hidden="true"><filter id="ink" x="-10%" y="-10%" width="120%" height="120%">
<feTurbulence type="fractalNoise" baseFrequency=".09" numOctaves="3" seed="4" result="grain"/>
<feDisplacementMap in="SourceGraphic" in2="grain" scale="3.500" result="rough"/>
<feColorMatrix in="grain" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -7 4.700" result="gaps"/>
<feComposite in="rough" in2="gaps" operator="in"/></filter>
<filter id="ink-light" x="-10%" y="-10%" width="120%" height="120%"><feTurbulence type="fractalNoise" baseFrequency=".35" numOctaves="2" seed="9" result="grain"/>
<feDisplacementMap in="SourceGraphic" in2="grain" scale="1.600" result="rough"/>
<feColorMatrix in="grain" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -6 4.300" result="gaps"/>
<feComposite in="rough" in2="gaps" operator="in"/></filter></svg>`;

// Counting by hand: four strokes and one across.
export function tally(votes) {
  const gates = [];
  let seed = votes * 7 + 3;
  const wobble = (size) => {
    seed = (seed * 9301 + 49297) % 233280;
    return ((seed / 233280 - 0.5) * size).toFixed(1);
  };
  for (let left = votes; left > 0; left -= 5) {
    const strokes = Math.min(left, 5);
    let d = '';
    for (let i = 0; i < Math.min(strokes, 4); i++) d += `M${5 + i * 7 + +wobble(1.6)} ${3 + +wobble(3)}L${5 + i * 7 + +wobble(3)} ${29 + +wobble(3)}`;
    if (strokes === 5) d += `M${0.5 + +wobble(1)} ${24 + +wobble(3)}L${31 + +wobble(1)} ${8 + +wobble(3)}`;
    gates.push(`<svg viewBox="0 0 32 32" aria-hidden="true"><path d="${d}"/></svg>`);
  }
  return `<span class="tally">${gates.join('')}</span>`;
}

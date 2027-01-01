// Folds ballot papers and carries them to the slot of the box.

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

export async function foldAndDrop(papers, target, land) {
  const folded = papers.map((paper) => {
    const at = paper.getBoundingClientRect();
    const holder = document.createElement('div');
    holder.className = 'folding';
    Object.assign(holder.style, { left: `${at.left}px`, top: `${at.top}px`, width: `${at.width}px`, height: `${at.height}px` });
    holder.style.setProperty('--paper', getComputedStyle(paper).getPropertyValue('--paper'));
    const half = (name) => {
      const copy = paper.cloneNode(true);
      copy.removeAttribute('id');
      copy.inert = true;
      copy.querySelectorAll('[id],[name]').forEach((el) => { el.removeAttribute('id'); el.removeAttribute('name'); });
      const piece = document.createElement('div');
      piece.className = `half ${name}`;
      const back = document.createElement('i');
      piece.append(copy, back);
      return piece;
    };
    const lower = half('lower');
    holder.append(half('upper'), lower);
    document.body.append(holder);
    paper.style.visibility = 'hidden';
    return { holder, lower, at };
  });

  const { x, y } = target();
  await Promise.all(folded.map(async ({ holder, lower, at }, i) => {
    await wait(i * 190);
    await lower.animate([{ transform: 'rotateX(0)' }, { transform: 'rotateX(179.9deg)' }],
      { duration: 460, easing: 'cubic-bezier(.5,0,.3,1)', fill: 'forwards' }).finished;
    const dx = x - (at.left + at.width / 2), dy = y - (at.top + at.height / 4);
    const small = 96 / at.width;
    await holder.animate([
      { transform: 'translate(0,0) scale(1) rotate(0)' },
      { transform: `translate(${dx * 0.55}px, ${dy * 0.5 - 130}px) scale(${(1 + small) / 2}) rotate(${i % 2 ? 7 : -7}deg)`, offset: 0.55 },
      { transform: `translate(${dx}px, ${dy - 46}px) scale(${small}) rotate(0)` },
    ], { duration: 760, easing: 'cubic-bezier(.45,0,.35,1)', fill: 'forwards' }).finished;
    holder.remove();
    land(i);
  }));
}

// Lists the outermost elements that reach past the right edge of the window,
// which is what makes a page scroll sideways. Run with:
//   agent-browser eval "$(cat .agents/skills/drupal-issue/overflow.js)"
(() => {
  const vw = document.documentElement.clientWidth;
  const out = [];
  document.querySelectorAll('body *').forEach((el) => {
    const r = el.getBoundingClientRect();
    if (!r.width || r.right <= vw + 1) {
      return;
    }
    // Report only the outermost element of each overflowing chain.
    for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) {
      if (p.getBoundingClientRect().right > vw + 1) {
        return;
      }
    }
    out.push(`${el.tagName.toLowerCase()}.${[...el.classList].slice(0, 3).join('.')} right=${Math.round(r.right)}`);
  });
  return JSON.stringify({ viewport: vw, pageWidth: document.documentElement.scrollWidth, scrollsSideways: document.documentElement.scrollWidth > vw, overflowing: out.slice(0, 20) });
})()

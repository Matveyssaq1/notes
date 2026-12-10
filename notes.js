(() => {
  const panel = document.querySelector('.preview-tools');
  const paper = document.querySelector('#sample-paper');
  const caption = document.querySelector('#demo-caption');
  const texts = {
    ink: 'Перо: рукописный конспект и рисунок на листе в клетку.',
    shape: 'Фигура: Notes выравнивает почти ровный прямоугольник.',
    lasso: 'Лассо: выделенное можно увеличить или уменьшить за угол.'
  };
  panel?.addEventListener('click', event => {
    const button = event.target.closest('button[data-mode]');
    if (!button || !paper || !caption || button.dataset.mode === paper.dataset.mode) return;
    const mode = button.dataset.mode;
    if (!Object.hasOwn(texts, mode)) return;
    paper.dataset.mode = mode;
    panel.querySelectorAll('button').forEach(item =>
      item.setAttribute('aria-pressed', String(item === button)));
    caption.textContent = texts[mode];
  });
  const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
  if (!motion.matches && 'IntersectionObserver' in window) {
    const io = new IntersectionObserver(entries => {
      entries.forEach(({target, isIntersecting}) => {
        if (!isIntersecting) return;
        target.classList.add('just-visible');
        io.unobserve(target);
      });
    }, {threshold: 0.12});
    document.querySelectorAll('[data-reveal]').forEach(node => io.observe(node));
  }
})();

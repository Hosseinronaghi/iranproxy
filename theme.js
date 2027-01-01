(() => {
  const root = document.documentElement;
  let dark = matchMedia('(prefers-color-scheme: dark)').matches;
  try {
    const saved = localStorage.getItem('iranproxy:theme');
    if (saved) dark = saved === 'dark';
  } catch {}
  function draw() {
    root.classList.toggle('dark', dark);
    document.querySelector('meta[name=theme-color]').content = dark ? '#0a1c21' : '#f7fbf9';
    const button = document.getElementById('theme');
    if (button) button.setAttribute('aria-pressed', String(dark));
  }
  draw();
  document.addEventListener('DOMContentLoaded', () => {
    const button = document.getElementById('theme');
    button.hidden = false;
    draw();
    button.addEventListener('click', () => {
      dark = !dark;
      draw();
      try { localStorage.setItem('iranproxy:theme', dark ? 'dark' : 'light'); } catch {}
    });
  });
})();

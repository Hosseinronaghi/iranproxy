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

// Both translations work without JavaScript. Keep the current section when switching languages.
document.addEventListener('DOMContentLoaded', () => {
  const language = document.querySelector('.language');
  if (!language) return;
  const target = new URL(language.href);
  function updateLink() {
    const section = location.hash.slice(1);
    const id = section.replace(/-fa$/, '');
    if (['privacy', 'code-signing'].includes(id)) {
      target.hash = id + (language.hreflang === 'fa' ? '-fa' : '');
    } else {
      target.hash = ['downloads', 'guide', 'features', 'windows', 'android', 'mac', 'license'].includes(section) ? section : '';
    }
    language.href = target.href;
  }
  updateLink();
  window.addEventListener('hashchange', updateLink);
});

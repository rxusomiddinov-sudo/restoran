// Shared JS for public website pages (nav, reveal animations, snow)
const toggle = document.querySelector('[data-nav-toggle]');
const nav = document.querySelector('[data-nav]');
if (toggle && nav) {
  toggle.addEventListener('click', () => nav.classList.toggle('open'));
  nav.querySelectorAll('a').forEach(a => a.addEventListener('click', () => nav.classList.remove('open')));
}

const revealItems = document.querySelectorAll('.reveal');
if ('IntersectionObserver' in window) {
  const io = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add('visible');
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12 });
  revealItems.forEach((el) => io.observe(el));
} else {
  revealItems.forEach((el) => el.classList.add('visible'));
}

function createSnow() {
  if (document.querySelector('.snow-layer')) return;
  const layer = document.createElement('div');
  layer.className = 'snow-layer';
  const count = Math.min(36, Math.max(18, Math.floor(window.innerWidth / 40)));
  for (let i = 0; i < count; i++) {
    const s = document.createElement('span');
    s.className = 'snowflake';
    s.textContent = '❄';
    const size = 10 + Math.random() * 14;
    s.style.left = Math.random() * 100 + 'vw';
    s.style.fontSize = size + 'px';
    s.style.opacity = (0.35 + Math.random() * 0.55).toFixed(2);
    s.style.animationDuration = (10 + Math.random() * 12).toFixed(2) + 's';
    s.style.animationDelay = (Math.random() * 10).toFixed(2) + 's';
    layer.appendChild(s);
  }
  document.body.appendChild(layer);
}
createSnow();

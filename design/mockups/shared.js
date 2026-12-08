// Shared by every mockup in this folder: common parts, pills, theme toggle.

const LOGO_TAB = `<a href="#" class="on logo-tab" aria-label="Today"><svg aria-hidden="true" width="36" height="36" viewBox="0 0 256 256"><path class="alveole" d="M220.67 84 L220.67 167.92 A27 27 0 0 1 207.17 191.3 L141.5 229.22 A27 27 0 0 1 114.5 229.22 L48.83 191.3 A27 27 0 0 1 35.33 167.92 L35.33 92.08 A27 27 0 0 1 48.83 68.7 L121.5 26.74 A13 13 0 0 1 134.5 49.26 L61.83 91.22 A1 1 0 0 0 61.33 92.08 L61.33 167.92 A1 1 0 0 0 61.83 168.78 L127.5 206.7 A1 1 0 0 0 128.5 206.7 L194.17 168.78 A1 1 0 0 0 194.67 167.92 L194.67 84 A13 13 0 0 1 220.67 84 Z"/><path class="grain" d="M150.84 61 A17 17 0 1 0 184.84 61 A17 17 0 1 0 150.84 61 Z"/></svg></a>`;

const PARTS = {
  'feed-head': `
<div style="display:flex;justify-content:space-between;align-items:flex-end">
<div><p class="date">Tuesday, December 8</p><h1 class="feed-title">All</h1></div>
<a href="settings.html" class="avatar" aria-label="Settings">B</a>
</div>
<div class="feed-pills">
<button class="pill" data-name="All"><span class="ms">grid_view</span>All</button>
<button class="pill" data-name="Machine learning"><span class="ms">hub</span>Machine learning</button>
<button class="pill" data-name="Hardware"><span class="ms">memory</span>Hardware</button>
<button class="pill" data-name="Batteries"><span class="ms">battery_charging_full</span>Batteries</button>
<button class="pill" data-name="Vision"><span class="ms">visibility</span>Vision</button>
</div>`,
  'nav': `
<nav>
${LOGO_TAB}
<a href="#"><span class="ms">list</span>Categories</a>
<a href="#"><span class="ms">bookmark</span>Saved</a>
<a href="#"><span class="ms">search</span>Search</a>
</nav>`,
  'back': `<div class="topbar"><button class="round" aria-label="Back"><span class="ms">arrow_back_ios_new</span></button></div>`,
};

// <div data-use="feed-head" data-selected="Hardware"></div> becomes the part, with that pill on.
document.querySelectorAll('[data-use]').forEach(el => {
  const t = document.createElement('template');
  t.innerHTML = PARTS[el.dataset.use];
  const sel = el.dataset.selected;
  if (sel) {
    t.content.querySelectorAll('.pill').forEach(p => p.classList.toggle('on', p.dataset.name === sel));
    t.content.querySelector('.feed-title').textContent = sel;
  }
  el.replaceWith(t.content);
});

// Pills: scroll to the selected one; a tap selects another and renames the title.
document.querySelectorAll('.feed-pills').forEach(row => {
  const on = row.querySelector('.pill.on');
  if (on) {
    const r = row.getBoundingClientRect(), o = on.getBoundingClientRect();
    if (o.right > r.right) row.scrollLeft += o.right - r.right + 20;
  }
  row.querySelectorAll('.pill').forEach(p => p.addEventListener('click', () => {
    row.querySelectorAll('.pill').forEach(x => x.classList.toggle('on', x === p));
    const title = row.closest('.phone').querySelector('.feed-title');
    if (title) title.textContent = p.dataset.name;
  }));
});

// Segmented controls (Settings > Theme)
document.querySelectorAll('.segmented').forEach(seg => seg.querySelectorAll('button').forEach(b =>
  b.addEventListener('click', () => seg.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b)))));

// Page header: back to the index, and a light/dark toggle remembered across pages.
const head = document.createElement('div');
head.className = 'page-head';
head.innerHTML = '<a href="index.html">← All mockups</a><button class="toggle"></button>';
document.body.prepend(head);
const toggle = head.querySelector('.toggle');
function setDark(dark) {
  document.querySelectorAll('.phone').forEach(p => p.classList.toggle('dark', dark));
  toggle.textContent = dark ? 'Light mode' : 'Dark mode';
  localStorage.setItem('butine-mockups-dark', dark ? '1' : '');
}
toggle.addEventListener('click', () => setDark(!document.querySelector('.phone.dark')));
setDark(localStorage.getItem('butine-mockups-dark') === '1');

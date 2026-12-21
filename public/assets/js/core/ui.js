export function qs(sel, root = document) { return root.querySelector(sel); }
export function qsa(sel, root = document) { return [...root.querySelectorAll(sel)]; }

export function show(el) { el?.classList.remove('hidden'); }
export function hide(el) { el?.classList.add('hidden'); }

export function setLoading(el, isLoading, text = 'Yuklanmoqda...') {
  if (!el) return;
  el.disabled = !!isLoading;
  el.dataset.originalText ??= el.textContent;
  el.textContent = isLoading ? text : el.dataset.originalText;
}

export function toast(message, type = 'info') {
  let root = qs('#toast-root');
  if (!root) {
    root = document.createElement('div');
    root.id = 'toast-root';
    root.className = 'toast-root';
    document.body.appendChild(root);
  }
  const item = document.createElement('div');
  item.className = `toast toast-${type}`;
  item.textContent = message;
  root.appendChild(item);
  setTimeout(() => item.remove(), 3200);
}

export function fmtMoney(value) {
  return new Intl.NumberFormat('uz-UZ').format(Number(value || 0)) + " so'm";
}

export function escapeHtml(str = '') {
  return String(str).replace(/[&<>"']/g, m => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[m]));
}

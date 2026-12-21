// Deterrent only: browser DevTools cannot be fully blocked from client-side JS.
// This reduces casual inspection (F12/Ctrl+Shift+I/right-click) but is NOT real security.
export function initSecurityGuard() {
  document.addEventListener('contextmenu', (e) => e.preventDefault());
  document.addEventListener('keydown', (e) => {
    const key = (e.key || '').toLowerCase();
    const blocked =
      key === 'f12' ||
      (e.ctrlKey && e.shiftKey && ['i', 'j', 'c'].includes(key)) ||
      (e.ctrlKey && key === 'u');
    if (blocked) {
      e.preventDefault();
      e.stopPropagation();
      return false;
    }
  }, true);

  // Basic debugger deterrent (triggers only when devtools is open in many browsers).
  setInterval(() => {
    const t = Date.now();
    // eslint-disable-next-line no-debugger
    debugger;
    if (Date.now() - t > 100) {
      document.body.innerHTML = '<div style="display:grid;place-items:center;height:100vh;font-family:Arial">Ruxsat yo\'q</div>';
    }
  }, 1500);
}

import { requireRole, signOut } from '../../core/auth.js';
import { qs, qsa, toast, escapeHtml, setLoading } from '../../core/ui.js';
import { TablesService } from '../../services/tables.service.js';

const profile = await requireRole(['admin', 'superadmin']).catch(() => null);
let branchId = null;

if (profile) {
  branchId = profile.branch_id;
  qs('#user-name').textContent = profile.full_name || profile.role;
  qs('#logout-btn').addEventListener('click', signOut);
  qs('#create-table-btn').addEventListener('click', createTable);
  if (!branchId) {
    qs('#tables-body').innerHTML = '<tr><td colspan="5" class="empty">Superadmin uchun filial tanlash keyingi bosqichda qo\'shiladi. Hozir admin branch bilan kiring.</td></tr>';
    qs('#branch-label').textContent = 'Branch topilmadi';
  } else {
    qs('#branch-label').textContent = `Branch ID: ${branchId}`;
    loadTables();
  }
}

async function loadTables() {
  try {
    const { data, error } = await TablesService.listByBranch(branchId);
    if (error) throw error;
    renderTables(data || []);
  } catch (e) {
    console.error(e);
    toast(e.message || 'Stollarni yuklab bo\'lmadi', 'error');
    qs('#tables-body').innerHTML = '<tr><td colspan="5" class="empty">Xatolik yoki RLS/migration muammosi.</td></tr>';
  }
}

function renderTables(rows) {
  const body = qs('#tables-body');
  if (!rows.length) { body.innerHTML = '<tr><td colspan="5" class="empty">Hali stol yo\'q</td></tr>'; return; }
  body.innerHTML = rows.map(t => {
    const activeQr = (t.qr_codes || []).find(q => q.is_active) || (t.qr_codes || [])[0];
    const qrStatus = activeQr ? (activeQr.is_active ? '<span class="badge ready">Faol QR</span>' : '<span class="badge cancelled">Nofaol</span>') : '<span class="badge warning">QR yo\'q</span>';
    return `
      <tr>
        <td><strong>${t.table_number}</strong></td>
        <td>${escapeHtml(t.name || '-')}</td>
        <td>${t.seats ?? '-'}</td>
        <td>${qrStatus}</td>
        <td>
          <div class="table-actions">
            <button class="btn secondary" data-qr-create="${t.id}" data-table-number="${t.table_number}">QR yaratish</button>
            ${activeQr ? `<button class="btn secondary" data-qr-show="${activeQr.token}" data-table-number="${t.table_number}">QR ko'rsatish</button>` : ''}
          </div>
        </td>
      </tr>`;
  }).join('');

  qsa('[data-qr-create]').forEach(btn => btn.addEventListener('click', () => createQr(btn.dataset.qrCreate, btn.dataset.tableNumber)));
  qsa('[data-qr-show]').forEach(btn => btn.addEventListener('click', () => showQr(btn.dataset.qrShow, btn.dataset.tableNumber)));
}

async function createTable() {
  const number = Number(qs('#table-number').value);
  const name = qs('#table-name').value.trim() || null;
  const seatsRaw = qs('#table-seats').value;
  const seats = seatsRaw ? Number(seatsRaw) : null;
  const msg = qs('#table-msg');
  msg.textContent = '';

  if (!branchId) return toast('Branch aniqlanmadi', 'error');
  if (!number || number < 1) { msg.textContent = 'Stol raqami noto\'g\'ri.'; return; }

  const btn = qs('#create-table-btn');
  setLoading(btn, true);
  try {
    const { data, error } = await TablesService.createTable({
      branch_id: branchId,
      table_number: number,
      name,
      seats,
      is_active: true
    });
    if (error) throw error;
    // auto-create QR for convenience
    await createQr(data.id, number, true);
    qs('#table-number').value = '';
    qs('#table-name').value = '';
    qs('#table-seats').value = '';
    msg.textContent = `Stol ${number} qo'shildi.`;
    await loadTables();
  } catch (e) {
    console.error(e);
    msg.textContent = e.message || 'Xatolik';
    toast(e.message || 'Stol qo\'shilmadi', 'error');
  } finally {
    setLoading(btn, false);
  }
}

function makeToken() {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return Array.from(bytes).map(b => b.toString(16).padStart(2, '0')).join('');
}

async function createQr(tableId, tableNumber, silent = false) {
  if (!branchId) return toast('Branch aniqlanmadi', 'error');
  try {
    const token = makeToken();
    const { data, error } = await TablesService.createQr({
      branch_id: branchId,
      table_id: tableId,
      token,
      is_active: true
    });
    if (error) throw error;
    if (!silent) toast(`Stol ${tableNumber} uchun QR yaratildi`, 'success');
    showQr(data.token, tableNumber);
    if (!silent) await loadTables();
  } catch (e) {
    console.error(e);
    toast(e.message || 'QR yaratilmadi', 'error');
  }
}

function showQr(token, tableNumber) {
  const link = `${location.origin}/menu.html?token=${encodeURIComponent(token)}`;
  const qrImg = `https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${encodeURIComponent(link)}`;
  qs('#qr-preview').innerHTML = `
    <div class="qr-box">
      <img class="qr-img" src="${qrImg}" alt="QR code" />
      <div style="min-width:240px; flex:1;">
        <div><span class="badge">Stol ${escapeHtml(String(tableNumber))}</span></div>
        <p style="margin:10px 0 6px;"><strong>Menyu havolasi</strong></p>
        <div class="qr-link">${escapeHtml(link)}</div>
        <div style="display:flex; gap:8px; margin-top:12px; flex-wrap:wrap;">
          <a class="btn secondary" href="${qrImg}" target="_blank" rel="noopener">QR rasmni ochish</a>
          <a class="btn secondary" href="${escapeHtml(link)}" target="_blank" rel="noopener">Linkni ochish</a>
          <button class="btn" id="copy-qr-link">Linkni nusxalash</button>
        </div>
        <p class="muted" style="margin-top:10px; font-size:12px;">QR rasmini saqlab, chop etib stolga qo'yishingiz mumkin.</p>
      </div>
    </div>`;
  const copyBtn = qs('#copy-qr-link');
  copyBtn?.addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(link); toast('Link nusxalandi', 'success'); }
    catch { toast('Nusxalab bo\'lmadi', 'error'); }
  });
}

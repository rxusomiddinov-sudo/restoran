import { requireRole, signOut } from '../../core/auth.js';
import { qs, escapeHtml, toast } from '../../core/ui.js';
import { table } from '../../core/api.js';
import { OrdersService } from '../../services/orders.service.js';
import { supabase } from '../../config/supabase-client.js';

let branchId = null;
const profile = await requireRole(['kitchen','admin','superadmin']).catch(() => null);
if (profile) {
  branchId = profile.branch_id;
  qs('#user-name').textContent = profile.full_name || profile.role;
  qs('#logout-btn').addEventListener('click', signOut);
  qs('#refresh-btn').addEventListener('click', load);
  await load();
  subscribe();
}

async function load() {
  try {
    let q = table('orders')
      .select('id,order_code,status,created_at,customer_note,table_id,tables(table_number),order_items(name_snapshot,quantity,note)')
      .in('status', ['new','preparing','ready','served'])
      .order('created_at', { ascending: true });
    if (branchId) q = q.eq('branch_id', branchId);
    const { data, error } = await q;
    if (error) throw error;
    render(data || []);
  } catch (e) {
    console.error(e);
    toast('Buyurtmalarni yuklab bo\'lmadi (env/migration tekshiring)', 'error');
  }
}

function render(rows) {
  const grid = qs('#kds-grid');
  if (!rows.length) { grid.innerHTML = '<div class="card"><div class="card-body empty">Faol buyurtma yo\'q</div></div>'; return; }
  grid.innerHTML = rows.map(o => `
    <div class="card kds-card">
      <div class="card-body">
        <div class="kds-head">
          <div>
            <div class="kds-code">#${escapeHtml(o.order_code)}</div>
            <div class="muted">Stol: ${escapeHtml(String(o.tables?.table_number ?? '-'))} • ${new Date(o.created_at).toLocaleTimeString('uz-UZ')}</div>
          </div>
          <span class="badge ${escapeHtml(o.status)}">${escapeHtml(o.status)}</span>
        </div>
        <ul class="kds-items">
          ${(o.order_items||[]).map(i => `<li><strong>${i.quantity}x</strong> ${escapeHtml(i.name_snapshot)} ${i.note ? `<span class="muted">(${escapeHtml(i.note)})</span>` : ''}</li>`).join('')}
        </ul>
        ${o.customer_note ? `<div class="muted">Izoh: ${escapeHtml(o.customer_note)}</div>` : ''}
        <div class="kds-actions">
          ${o.status === 'new' ? `<button class="btn" data-action="preparing" data-id="${o.id}">Tayyorlash</button>` : ''}
          ${o.status === 'preparing' ? `<button class="btn" data-action="ready" data-id="${o.id}">Tayyor</button>` : ''}
          ${o.status === 'ready' ? `<span class="muted">Kassaga tayyor</span>` : ''}
        </div>
      </div>
    </div>`).join('');
  grid.querySelectorAll('[data-action]').forEach(btn => btn.addEventListener('click', onAction));
}

async function onAction(e) {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    await OrdersService.updateStatus(btn.dataset.id, btn.dataset.action);
    await load();
  } catch (err) {
    console.error(err); toast(err.message || 'Status yangilanmadi', 'error'); btn.disabled = false;
  }
}

function subscribe() {
  try {
    supabase.channel('kitchen-orders')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'orders' }, () => load())
      .subscribe();
  } catch (e) { console.warn('Realtime unavailable', e); }
}

import { requireRole, signOut } from '../../core/auth.js';
import { qs, fmtMoney, escapeHtml, toast } from '../../core/ui.js';
import { table } from '../../core/api.js';

const profile = await requireRole(['superadmin']).catch(() => null);
if (profile) {
  qs('#user-name').textContent = profile.full_name || profile.role;
  qs('#logout-btn').addEventListener('click', signOut);
  load();
}

async function load() {
  try {
    const [branches, orders, payments, requests] = await Promise.all([
      table('branches').select('id', { count: 'exact', head: true }),
      table('orders').select('id,order_code,status,total,created_at,branches(name)').order('created_at', { ascending: false }).limit(10),
      table('payments').select('amount,paid_at').gte('paid_at', new Date().toISOString().slice(0,10)),
      table('employee_requests').select('id', { count: 'exact', head: true }).eq('status', 'pending')
    ]);
    qs('#stat-branches').textContent = branches.count ?? 0;
    qs('#stat-orders').textContent = orders.data?.length ?? 0;
    qs('#stat-revenue').textContent = fmtMoney((payments.data || []).reduce((s,p)=>s + Number(p.amount||0), 0));
    qs('#stat-requests').textContent = requests.count ?? 0;
    renderOrders(orders.data || []);
  } catch (e) {
    console.warn(e);
    toast('Supabase ulanmagan yoki jadval tayyor emas. Env ni tekshiring.', 'error');
  }
}

function renderOrders(rows) {
  const body = qs('#orders-body');
  if (!rows.length) return;
  body.innerHTML = rows.map(o => `
    <tr>
      <td><strong>${escapeHtml(o.order_code)}</strong></td>
      <td>${escapeHtml(o.branches?.name || '-')}</td>
      <td><span class="badge ${escapeHtml(o.status)}">${escapeHtml(o.status)}</span></td>
      <td>${fmtMoney(o.total)}</td>
      <td>${new Date(o.created_at).toLocaleString('uz-UZ')}</td>
    </tr>`).join('');
}

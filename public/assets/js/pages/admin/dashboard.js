import { requireRole, signOut } from '../../core/auth.js';
import { qs, fmtMoney, toast } from '../../core/ui.js';
import { table } from '../../core/api.js';

const profile = await requireRole(['admin']).catch(() => null);
if (profile) {
  qs('#user-name').textContent = profile.full_name || profile.role;
  qs('#logout-btn').addEventListener('click', signOut);
  load(profile);
}

async function load(profile) {
  try {
    const branchId = profile.branch_id;
    const today = new Date().toISOString().slice(0,10);
    const [orders, payments, menu, branch] = await Promise.all([
      table('orders').select('id,status,created_at').eq('branch_id', branchId).gte('created_at', today),
      table('payments').select('amount').eq('branch_id', branchId).gte('paid_at', today),
      table('branch_menu_items').select('id', { count: 'exact', head: true }).eq('branch_id', branchId),
      table('branches').select('name,address,phone').eq('id', branchId).single()
    ]);
    const rows = orders.data || [];
    qs('#stat-orders').textContent = rows.length;
    qs('#stat-new').textContent = rows.filter(r => r.status === 'new').length;
    qs('#stat-revenue').textContent = fmtMoney((payments.data || []).reduce((s,p)=>s + Number(p.amount||0), 0));
    qs('#stat-menu').textContent = menu.count ?? 0;
    qs('#branch-info').textContent = branch.data ? `${branch.data.name} • ${branch.data.address || ''} ${branch.data.phone || ''}` : 'Filial topilmadi';
  } catch (e) {
    console.warn(e);
    toast('Supabase ulanmagan. env.js va migratsiyalarni tekshiring.', 'error');
  }
}

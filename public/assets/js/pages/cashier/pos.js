import { requireRole, signOut } from '../../core/auth.js';
import { qs, fmtMoney, escapeHtml, toast, setLoading } from '../../core/ui.js';
import { OrdersService } from '../../services/orders.service.js';

let current = null;
const profile = await requireRole(['cashier','admin','superadmin']).catch(() => null);
if (profile) {
  qs('#user-name').textContent = profile.full_name || profile.role;
  qs('#logout-btn').addEventListener('click', signOut);
  bind();
}

function bind() {
  qs('#find-btn').addEventListener('click', findOrder);
  qs('#clear-btn').addEventListener('click', clearOrder);
  qs('#pay-btn').addEventListener('click', pay);
  qs('#code-input').addEventListener('keydown', (e) => { if (e.key === 'Enter') findOrder(); });
}

async function findOrder() {
  const code = qs('#code-input').value.trim();
  qs('#pos-msg').textContent = '';
  if (!/^\d{5}$/.test(code)) { qs('#pos-msg').textContent = 'Kod 5 xonali bo\'lishi kerak.'; return; }
  const btn = qs('#find-btn'); setLoading(btn, true);
  try {
    const data = await OrdersService.findByCode(code);
    if (!data) { clearOrder(); qs('#pos-msg').textContent = 'Faol buyurtma topilmadi.'; return; }
    current = data;
    renderOrder(data);
  } catch (e) {
    console.error(e); toast(e.message || 'Qidiruvda xatolik', 'error');
  } finally { setLoading(btn, false); }
}

function renderOrder(data) {
  const o = data.order;
  qs('#order-status').textContent = o.status;
  qs('#order-status').className = `badge ${o.status}`;
  qs('#order-meta').textContent = `Kod: ${o.order_code} • Stol: ${data.table?.table_number ?? '-'} • Vaqt: ${new Date(o.created_at).toLocaleString('uz-UZ')}`;
  const items = data.items || [];
  qs('#items-body').innerHTML = items.map(i => `<tr><td>${escapeHtml(i.name_snapshot)}</td><td>${i.quantity}</td><td>${fmtMoney(i.line_total)}</td></tr>`).join('') || '<tr><td colspan="3" class="empty">Item yo\'q</td></tr>';
  qs('#order-total').textContent = fmtMoney(o.total);
  qs('#pay-btn').disabled = ['paid','closed','cancelled'].includes(o.status);
}

function clearOrder() {
  current = null;
  qs('#order-status').textContent = '-'; qs('#order-status').className = 'badge';
  qs('#order-meta').textContent = 'Kod kiritilmagan.';
  qs('#items-body').innerHTML = '<tr><td colspan="3" class="empty">Buyurtma topilmagan</td></tr>';
  qs('#order-total').textContent = "0 so'm";
  qs('#pay-btn').disabled = true;
}

async function pay() {
  if (!current) return;
  const btn = qs('#pay-btn'); setLoading(btn, true);
  try {
    await OrdersService.closePayment({
      p_order_id: current.order.id,
      p_method: qs('#pay-method').value,
      p_amount: current.order.total,
      p_reference: null,
      p_cash_register_id: null
    });
    toast('To\'lov muvaffaqiyatli yopildi', 'success');
    qs('#pos-msg').textContent = `Buyurtma ${current.order.order_code} yopildi.`;
    clearOrder();
    qs('#code-input').value = '';
  } catch (e) {
    console.error(e); toast(e.message || 'To\'lovda xatolik', 'error');
  } finally { setLoading(btn, false); }
}

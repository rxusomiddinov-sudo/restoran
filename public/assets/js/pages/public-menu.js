import { OrdersService } from '../services/orders.service.js';
import { qs, qsa, fmtMoney, escapeHtml, toast, setLoading } from '../core/ui.js';

const params = new URLSearchParams(location.search);
const token = params.get('token');
const demo = params.get('demo');

let menu = [];
let cart = [];
let tableInfo = null;
let activeCategory = 'all';

init();

async function init() {
  qs('#close-result').addEventListener('click', () => qs('#result-modal').classList.remove('show'));
  qs('#submit-order').addEventListener('click', submitOrder);

  if (demo) {
    tableInfo = { branch_id: null, table_id: null, table_number: 1, branch_name: 'Demo filial' };
    qs('#branch-name').textContent = 'Demo menyu';
    qs('#table-info').textContent = 'Demo rejim (Supabase ulanmagan).';
    menu = demoMenu();
    renderCategories();
    renderMenu();
    return;
  }

  if (!token) {
    qs('#table-info').textContent = 'QR token topilmadi. Havola: /menu.html?token=TABLE_TOKEN';
    qs('#menu-grid').innerHTML = '<div class="card"><div class="card-body empty">Token yo\'q</div></div>';
    return;
  }

  try {
    const resolved = await OrdersService.resolveTableToken(token);
    tableInfo = Array.isArray(resolved) ? resolved[0] : resolved;
    if (!tableInfo) {
      qs('#table-info').textContent = 'Stol/QR topilmadi yoki nofaol.';
      qs('#menu-grid').innerHTML = '<div class="card"><div class="card-body empty">QR yaroqsiz</div></div>';
      return;
    }
    qs('#branch-name').textContent = tableInfo.branch_name || 'Menyu';
    qs('#table-info').textContent = `Stol: ${tableInfo.table_number}`;
    menu = await OrdersService.getPublicMenu(tableInfo.branch_id);
    renderCategories();
    renderMenu();
  } catch (e) {
    console.error(e);
    qs('#table-info').textContent = 'Menyuni yuklashda xatolik.';
    qs('#menu-grid').innerHTML = '<div class="card"><div class="card-body empty">Supabase ulanmagan yoki env.js to\'ldirilmagan.</div></div>';
  }
}

function renderCategories() {
  const cats = [{ id: 'all', name: 'Hammasi' }, ...new Map(menu.filter(m => m.category_id).map(m => [m.category_id, { id: m.category_id, name: m.category_name || 'Kategoriya' }])).values()];
  qs('#cats').innerHTML = cats.map(c => `<button class="cat-btn ${c.id==='all'?'active':''}" data-cat="${escapeHtml(String(c.id))}">${escapeHtml(c.name)}</button>`).join('');
  qsa('.cat-btn').forEach(btn => btn.addEventListener('click', () => {
    activeCategory = btn.dataset.cat;
    qsa('.cat-btn').forEach(b => b.classList.toggle('active', b === btn));
    renderMenu();
  }));
}

function renderMenu() {
  const items = menu.filter(m => activeCategory === 'all' || String(m.category_id) === String(activeCategory));
  if (!items.length) { qs('#menu-grid').innerHTML = '<div class="card"><div class="card-body empty">Menyu topilmadi</div></div>'; return; }
  qs('#menu-grid').innerHTML = items.map(m => `
    <div class="card menu-item"><div class="card-body">
      ${m.image_url ? `<img src="${escapeHtml(m.image_url)}" alt="${escapeHtml(m.name)}" />` : `<img alt="" />`}
      <h3>${escapeHtml(m.name)}</h3>
      <p>${escapeHtml(m.description || '')}</p>
      <div class="price-row">
        <strong>${fmtMoney(m.price)}</strong>
        <button class="btn" data-add="${escapeHtml(m.menu_item_id)}">Qo'shish</button>
      </div>
    </div></div>`).join('');
  qsa('[data-add]').forEach(btn => btn.addEventListener('click', () => addToCart(btn.dataset.add)));
}

function addToCart(menuItemId) {
  const item = menu.find(m => String(m.menu_item_id) === String(menuItemId));
  if (!item) return;
  const existing = cart.find(c => c.menu_item_id === item.menu_item_id);
  if (existing) existing.quantity += 1;
  else cart.push({ menu_item_id: item.menu_item_id, name: item.name, price: Number(item.price), quantity: 1 });
  renderCart();
}

function renderCart() {
  qs('#cart-count').textContent = `${cart.reduce((s,i)=>s+i.quantity,0)} ta`;
  qs('#cart-total').textContent = fmtMoney(cart.reduce((s,i)=>s + i.price*i.quantity, 0));
  if (!cart.length) { qs('#cart-lines').innerHTML = '<div class="empty">Savat bo\'sh</div>'; return; }
  qs('#cart-lines').innerHTML = cart.map((i, idx) => `
    <div class="cart-line">
      <div><strong>${escapeHtml(i.name)}</strong> <span class="muted">x${i.quantity}</span></div>
      <div style="display:flex; gap:8px; align-items:center;">
        <span>${fmtMoney(i.price*i.quantity)}</span>
        <button class="btn secondary" data-dec="${idx}" style="padding:4px 8px;">-</button>
        <button class="btn secondary" data-inc="${idx}" style="padding:4px 8px;">+</button>
      </div>
    </div>`).join('');
  qsa('[data-inc]').forEach(b => b.addEventListener('click', () => { cart[+b.dataset.inc].quantity++; renderCart(); }));
  qsa('[data-dec]').forEach(b => b.addEventListener('click', () => {
    const i = cart[+b.dataset.dec]; i.quantity--; if (i.quantity <= 0) cart.splice(+b.dataset.dec,1); renderCart();
  }));
}

async function submitOrder() {
  if (!cart.length) { toast('Savat bo\'sh', 'error'); return; }
  if (demo) { showResult({ order_code: '12345', total: cart.reduce((s,i)=>s+i.price*i.quantity,0) }); cart=[]; renderCart(); return; }
  if (!token || !tableInfo) { toast('QR token yaroqsiz', 'error'); return; }
  const btn = qs('#submit-order'); setLoading(btn, true);
  try {
    const payload = {
      p_table_token: token,
      p_items: cart.map(i => ({ menu_item_id: i.menu_item_id, quantity: i.quantity })),
      p_customer_note: qs('#order-note').value.trim() || null
    };
    const res = await OrdersService.createPublicOrder(payload);
    const row = Array.isArray(res) ? res[0] : res;
    showResult(row);
    cart = [];
    qs('#order-note').value = '';
    renderCart();
  } catch (e) {
    console.error(e); toast(e.message || 'Buyurtma yuborilmadi', 'error');
  } finally { setLoading(btn, false); }
}

function showResult(row) {
  qs('#result-code').textContent = row?.order_code || '-----';
  qs('#result-total').textContent = `Jami: ${fmtMoney(row?.total || 0)}`;
  qs('#result-modal').classList.add('show');
}

function demoMenu() {
  return [
    { menu_item_id: 'd1', category_id: 'c1', category_name: 'Issiq taomlar', name: 'Osh', description: 'An\'anaviy palov', image_url: '', price: 35000, is_available: true },
    { menu_item_id: 'd2', category_id: 'c1', category_name: 'Issiq taomlar', name: 'Lag\'mon', description: 'Qo\'l lag\'mon', image_url: '', price: 32000, is_available: true },
    { menu_item_id: 'd3', category_id: 'c2', category_name: 'Ichimliklar', name: 'Choy', description: 'Ko\'k choy', image_url: '', price: 5000, is_available: true }
  ];
}

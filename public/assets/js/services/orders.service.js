import { rpc, table } from '../core/api.js';

export const OrdersService = {
  getPublicMenu(branchId) { return rpc('get_public_menu', { p_branch_id: branchId }); },
  resolveTableToken(token) { return rpc('resolve_table_by_token', { p_token: token }); },
  createPublicOrder(payload) { return rpc('create_public_order', payload); },
  findByCode(code) { return rpc('find_order_by_code', { p_code: code }); },
  updateStatus(orderId, status) { return rpc('update_order_status', { p_order_id: orderId, p_new_status: status }); },
  closePayment(payload) { return rpc('close_order_payment', payload); },
  listByBranch(branchId) {
    return table('orders').select('*, tables(table_number), order_items(*)').eq('branch_id', branchId).order('created_at', { ascending: false }).limit(100);
  }
};

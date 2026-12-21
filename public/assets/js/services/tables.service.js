import { table } from '../core/api.js';

export const TablesService = {
  async listByBranch(branchId) {
    return table('tables')
      .select('*, qr_codes(id, token, is_active, created_at)')
      .eq('branch_id', branchId)
      .order('table_number');
  },
  async createTable(payload) {
    return table('tables').insert(payload).select().single();
  },
  async createQr(payload) {
    return table('qr_codes').insert(payload).select().single();
  },
  async deactivateQr(id) {
    return table('qr_codes').update({ is_active: false }).eq('id', id).select().single();
  }
};

import { table } from '../core/api.js';

export const BranchesService = {
  list() { return table('branches').select('*').order('created_at', { ascending: false }); },
  create(payload) { return table('branches').insert(payload).select().single(); },
  update(id, payload) { return table('branches').update(payload).eq('id', id).select().single(); }
};

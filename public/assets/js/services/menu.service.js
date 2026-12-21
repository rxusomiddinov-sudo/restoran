import { table } from '../core/api.js';

export const MenuService = {
  listCategories() { return table('categories').select('*').order('sort_order'); },
  listMenuItems() { return table('menu_items').select('*, categories(name)').order('name'); },
  listBranchMenu(branchId) {
    return table('branch_menu_items').select('*, menu_items(*, categories(name))').eq('branch_id', branchId);
  }
};

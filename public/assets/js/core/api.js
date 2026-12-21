import { supabase } from '../config/supabase-client.js';

export function handleError(error, fallback = 'Xatolik yuz berdi') {
  console.error(error);
  return error?.message || fallback;
}

export async function rpc(name, params = {}) {
  const { data, error } = await supabase.rpc(name, params);
  if (error) throw error;
  return data;
}

export function table(name) {
  return supabase.from(name);
}

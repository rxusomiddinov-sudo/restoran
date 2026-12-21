import { supabase } from '../config/supabase-client.js';

export async function getSession() {
  const { data } = await supabase.auth.getSession();
  return data.session;
}

export async function getProfile() {
  const session = await getSession();
  if (!session) return null;
  const { data, error } = await supabase
    .from('profiles')
    .select('id, full_name, role_id, branch_id, organization_id, is_active, roles(name)')
    .eq('id', session.user.id)
    .single();
  if (error) throw error;
  return { ...data, role: data.roles?.name };
}

export async function signIn(email, password) {
  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw error;
  return data;
}

export async function signOut() {
  await supabase.auth.signOut();
  window.location.href = '/login.html';
}

export async function requireRole(allowedRoles = []) {
  const profile = await getProfile();
  if (!profile) {
    window.location.href = '/login.html';
    return null;
  }
  if (!profile.is_active) {
    await signOut();
    return null;
  }
  if (allowedRoles.length && !allowedRoles.includes(profile.role)) {
    window.location.href = '/unauthorized.html';
    return null;
  }
  return profile;
}

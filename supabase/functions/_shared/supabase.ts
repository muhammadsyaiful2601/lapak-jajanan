import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2'

/**
 * Client service-role hanya dipakai di server (Edge Function).
 * Jangan pernah mengirim SUPABASE_SERVICE_ROLE_KEY ke browser.
 */
export function adminClient(): SupabaseClient {
  const url = Deno.env.get('SUPABASE_URL')
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

  if (!url || !serviceRoleKey) {
    throw new Error(
      'SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY wajib tersedia di environment Edge Function.',
    )
  }

  return createClient(url, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
}

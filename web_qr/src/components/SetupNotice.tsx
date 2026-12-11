import { isSupabaseConfigured } from '../lib/supabase'

/** Muncul saat konfigurasi Supabase belum tersedia. */
export function SetupNotice() {
  if (isSupabaseConfigured) return null

  return (
    <div className="notice">
        <strong>Supabase belum dikonfigurasi</strong>
      <p>
        Katalog dan pesanan tidak dimuat. Isi <code>.env</code> dari <code>.env.example</code> untuk menyambungkan aplikasi ke Supabase.
      </p>
    </div>
  )
}

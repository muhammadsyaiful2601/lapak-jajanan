-- ============================================================================
-- Lapak Jajanan — Generator Kode Tiket Otomatis (TKT-101, TKT-102, ...)
-- ----------------------------------------------------------------------------
-- Jalankan SETELAH `database_schema.sql`:
--   psql "<connection-string>" -f database/rpc_ticket_code.sql
-- atau tempel seluruh isi file ini pada SQL Editor Supabase.
--
-- Kenapa memakai sequence?
--   `orders.ticket_code` bersifat UNIQUE. Bila dua perangkat membuat pesanan
--   pada saat yang sama, pendekatan "SELECT MAX(...) + 1" di sisi klien bisa
--   menghasilkan kode yang sama. Sequence PostgreSQL bersifat atomik sehingga
--   setiap pemanggilan `next_ticket_code()` selalu memberi nomor berbeda.
-- ============================================================================

create sequence if not exists public.ticket_code_seq start with 101;

-- Selaraskan sequence dengan data yang sudah ada agar tidak terjadi bentrok
-- ketika fungsi dipasang pada database yang sudah berisi pesanan.
do $$
declare
  max_sequence integer;
begin
  select coalesce(
           max((regexp_match(ticket_code, '^TKT-([0-9]+)$'))[1]::integer),
           100
         )
    into max_sequence
    from public.orders
   where ticket_code ~ '^TKT-[0-9]+$';

  -- Argumen `false` berarti nilai berikutnya dari nextval() adalah
  -- max_sequence + 1.
  perform setval('public.ticket_code_seq', greatest(max_sequence, 100) + 1, false);
end;
$$;

create or replace function public.next_ticket_code()
returns text
language sql
security definer
set search_path = public
as $$
  select 'TKT-' || nextval('public.ticket_code_seq')::text;
$$;

comment on function public.next_ticket_code() is
  'Menghasilkan kode tiket berikutnya secara atomik, mis. TKT-101.';

grant usage, select on sequence public.ticket_code_seq to anon, authenticated;
grant execute on function public.next_ticket_code() to anon, authenticated;

-- Contoh pemakaian:
--   select public.next_ticket_code();  -- TKT-101, lalu TKT-102, dst.
--
-- Verifikasi:
--   select ticket_code from public.orders order by created_at desc limit 5;

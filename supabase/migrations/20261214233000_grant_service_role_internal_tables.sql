-- ============================================================================
-- Migration 003: Grant privilege DML pada tabel internal ke service_role
-- Diperlukan agar RPC SECURITY INVOKER (check_rate_limit &
-- create_order_idempotent) dapat diakses Edge Functions melalui service_role.
-- PUBLIC, anon, dan authenticated tetap tidak memiliki akses apa pun.
-- ============================================================================

GRANT SELECT, INSERT, UPDATE, DELETE
ON TABLE
  public.edge_rate_limits,
  public.order_idempotency_keys
TO service_role;

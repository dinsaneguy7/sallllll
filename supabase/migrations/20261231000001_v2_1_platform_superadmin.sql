-- =============================================================================
-- KioskKhata v2.1 — Platform Superadmin & Zero-Tech Admin Governance
-- Migration: 20261231000001_v2_1_platform_superadmin.sql
-- Target: Supabase PostgreSQL 17 (ap-southeast-1)
--
-- Changes:
--   1. Adds `public.platform_admins` table (maps Supabase `auth.users` -> superadmin)
--   2. Adds `public.is_superadmin()` SECURITY DEFINER helper (anon/public revoked)
--   3. Updates `is_tenant_member`, `is_tenant_owner`, `has_branch_access`, and
--      `has_branch_write_role` so active superadmins have cross-tenant governance
--   4. Restricts `tenants` creation & deletion strictly to `is_superadmin()`
--   5. Enables RLS on `public.platform_admins`
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Platform Admins (Superadmin Registry)
-- -----------------------------------------------------------------------------
create table if not exists public.platform_admins (
    user_id      uuid primary key references auth.users(id) on delete cascade,
    email        text,
    display_name text,
    is_active    boolean not null default true,
    created_at   timestamptz not null default now(),
    updated_at   timestamptz not null default now()
);

drop trigger if exists trg_platform_admins_touch_updated on public.platform_admins;
create trigger trg_platform_admins_touch_updated
    before update on public.platform_admins
    for each row execute function public.touch_updated_at();

-- -----------------------------------------------------------------------------
-- 2. Superadmin Helper Function (SECURITY DEFINER, anon revoked)
-- -----------------------------------------------------------------------------
create or replace function public.is_superadmin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from public.platform_admins pa
        where pa.user_id = auth.uid()
          and pa.is_active = true
    );
$$;

revoke execute on function public.is_superadmin() from public, anon;
grant execute on function public.is_superadmin() to authenticated;

-- -----------------------------------------------------------------------------
-- 3. Update Existing RLS Helpers for Superadmin Access
-- -----------------------------------------------------------------------------
create or replace function public.is_tenant_member(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_superadmin() or exists (
        select 1
        from public.tenant_memberships m
        where m.tenant_id = p_tenant_id
          and m.user_id = auth.uid()
          and m.is_active = true
    );
$$;

create or replace function public.is_tenant_owner(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_superadmin() or exists (
        select 1
        from public.tenant_memberships m
        where m.tenant_id = p_tenant_id
          and m.user_id = auth.uid()
          and m.role = 'owner'
          and m.is_active = true
    );
$$;

create or replace function public.has_branch_access(p_tenant_id uuid, p_branch_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_superadmin() or exists (
        select 1
        from public.tenant_memberships m
        where m.tenant_id = p_tenant_id
          and m.user_id = auth.uid()
          and m.is_active = true
          and (m.branch_id is null or m.branch_id = p_branch_id)
    );
$$;

create or replace function public.has_branch_write_role(p_tenant_id uuid, p_branch_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_superadmin() or exists (
        select 1
        from public.tenant_memberships m
        where m.tenant_id = p_tenant_id
          and m.user_id = auth.uid()
          and m.is_active = true
          and m.role in ('owner', 'manager')
          and (m.branch_id is null or m.branch_id = p_branch_id)
    );
$$;

revoke execute on function public.is_tenant_member(uuid) from public, anon;
revoke execute on function public.is_tenant_owner(uuid) from public, anon;
revoke execute on function public.has_branch_access(uuid, text) from public, anon;
revoke execute on function public.has_branch_write_role(uuid, text) from public, anon;
grant execute on function public.is_tenant_member(uuid) to authenticated;
grant execute on function public.is_tenant_owner(uuid) to authenticated;
grant execute on function public.has_branch_access(uuid, text) to authenticated;
grant execute on function public.has_branch_write_role(uuid, text) to authenticated;

-- -----------------------------------------------------------------------------
-- 4. RLS on `platform_admins` & Superadmin-only Tenant Provisioning
-- -----------------------------------------------------------------------------
alter table public.platform_admins enable row level security;

drop policy if exists platform_admins_select on public.platform_admins;
create policy platform_admins_select on public.platform_admins
    for select using (user_id = auth.uid() or public.is_superadmin());

drop policy if exists platform_admins_manage on public.platform_admins;
create policy platform_admins_manage on public.platform_admins
    for all using (public.is_superadmin())
    with check (public.is_superadmin());

-- Restrict tenant creation/deletion to platform superadmins
drop policy if exists tenants_insert on public.tenants;
create policy tenants_insert on public.tenants
    for insert with check (public.is_superadmin());

drop policy if exists tenants_delete on public.tenants;
create policy tenants_delete on public.tenants
    for delete using (public.is_superadmin());

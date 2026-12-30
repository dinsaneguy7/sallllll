-- =============================================================================
-- KioskKhata v2.0 — Multi-Tenant & Multi-Branch PostgreSQL Schema + RLS
-- Migration: 20261230000001_v2_multitenant_schema.sql
-- Target: Supabase PostgreSQL 17 (ap-southeast-1 recommended)
--
-- Design goals:
--   1. Multi-tenant SaaS isolation (`tenants` -> `branches` -> shop data)
--   2. Seamless 1:1 mapping from local v1.10 `AppDatabase` models:
--      businesses -> branches, owners, staff, service_nodes,
--      service_node_images, staff_service_permissions, daily_counters,
--      queue_customers, attendance_logs
--   3. Hybrid sync support (`sync_version`, `updated_at`, `deleted_at`,
--      `last_modified_by_device`) for deterministic offline-first merging
--   4. Row Level Security (RLS) enabled on EVERY table using `auth.uid()`
--      and `tenant_memberships`
--   5. Supabase Realtime publication for live kiosk / owner / staff sync
-- =============================================================================

create extension if not exists "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. Tenants (SaaS Organization / Brand)
-- -----------------------------------------------------------------------------
create table if not exists public.tenants (
    id          uuid primary key default gen_random_uuid(),
    name        text not null check (length(trim(name)) > 0),
    slug        text not null unique check (length(trim(slug)) > 0),
    plan        text not null default 'free' check (plan in ('free', 'starter', 'pro', 'enterprise')),
    is_active   boolean not null default true,
    created_at  timestamptz not null default now(),
    updated_at  timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 2. Branches (Physical Shop Locations — maps 1:1 to v1.10 `Business`)
-- -----------------------------------------------------------------------------
create table if not exists public.branches (
    id                      text primary key, -- preserves local IDs or UUID text
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    name                    text not null check (length(trim(name)) > 0),
    location                text not null check (length(trim(location)) > 0),
    phone                   text not null check (phone ~ '^[0-9]{10}$'),
    open_time               text not null, -- HH:MM 24h local
    close_time              text not null, -- HH:MM 24h local
    off_days                jsonb not null default '[]'::jsonb,
    override_reasons        jsonb not null default '["Preferred staff is busy","Preferred staff is on break / away","Customer agreed to switch staff","Service skill mismatch","Urgent walk-in request"]'::jsonb,
    is_live                 boolean not null default false,
    sync_mode_default       text not null default 'hybrid' check (sync_mode_default in ('offline_only', 'hybrid', 'cloud_only')),
    timezone                text not null default 'Asia/Kathmandu',
    sync_version            bigint not null default 1,
    last_modified_by_device text,
    created_at              timestamptz not null default now(),
    updated_at              timestamptz not null default now(),
    deleted_at              timestamptz,
    check (open_time <> close_time)
);

create index if not exists idx_branches_tenant on public.branches (tenant_id) where deleted_at is null;

-- -----------------------------------------------------------------------------
-- 3. Tenant Memberships (Maps Supabase `auth.users` -> tenant / branch / role)
-- -----------------------------------------------------------------------------
create table if not exists public.tenant_memberships (
    id          uuid primary key default gen_random_uuid(),
    tenant_id   uuid not null references public.tenants(id) on delete cascade,
    user_id     uuid not null references auth.users(id) on delete cascade,
    -- NULL branch_id = access to ALL branches in the tenant (e.g. Owner/Admin)
    branch_id   text references public.branches(id) on delete cascade,
    role        text not null check (role in ('owner', 'manager', 'staff', 'kiosk')),
    is_active   boolean not null default true,
    created_at  timestamptz not null default now(),
    updated_at  timestamptz not null default now()
);

create unique index if not exists idx_memberships_unique_scope
    on public.tenant_memberships (tenant_id, user_id, coalesce(branch_id, '__ALL__'));
create index if not exists idx_memberships_user on public.tenant_memberships (user_id) where is_active = true;

-- -----------------------------------------------------------------------------
-- 4. Device Registry (Tracks Kiosk / Owner / Staff devices for sync auditing)
-- -----------------------------------------------------------------------------
create table if not exists public.devices (
    id              text primary key,
    tenant_id       uuid not null references public.tenants(id) on delete cascade,
    branch_id       text references public.branches(id) on delete set null,
    device_name     text not null check (length(trim(device_name)) > 0),
    device_role     text not null check (device_role in ('kiosk', 'owner', 'staff')),
    sync_mode       text not null default 'hybrid' check (sync_mode in ('offline_only', 'hybrid', 'cloud_only')),
    last_synced_at  timestamptz,
    app_version     text,
    is_active       boolean not null default true,
    created_at      timestamptz not null default now(),
    updated_at      timestamptz not null default now()
);

create index if not exists idx_devices_tenant_branch on public.devices (tenant_id, branch_id);

-- -----------------------------------------------------------------------------
-- 5. Owners (Maps 1:1 to v1.10 `Owner` — hashed PIN only, never plaintext)
-- -----------------------------------------------------------------------------
create table if not exists public.owners (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    auth_user_id            uuid references auth.users(id) on delete set null,
    name                    text not null check (length(trim(name)) > 0),
    phone                   text not null check (phone ~ '^[0-9]{10}$'),
    email                   text,
    address                 text not null check (length(trim(address)) > 0),
    pin_hash                text not null,
    pin_salt                text not null,
    is_primary              boolean not null default false,
    serves_customers        boolean not null default false,
    staff_id                text, -- linked after staff table created
    sync_version            bigint not null default 1,
    last_modified_by_device text,
    created_at              timestamptz not null default now(),
    updated_at              timestamptz not null default now(),
    deleted_at              timestamptz
);

create index if not exists idx_owners_branch on public.owners (tenant_id, branch_id) where deleted_at is null;

-- -----------------------------------------------------------------------------
-- 6. Staff (Maps 1:1 to v1.10 `Staff`)
-- -----------------------------------------------------------------------------
create table if not exists public.staff (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    auth_user_id            uuid references auth.users(id) on delete set null,
    name                    text not null check (length(trim(name)) > 0),
    phone                   text not null check (phone ~ '^[0-9]{10}$'),
    staff_code              text,
    password_hash           text,
    password_salt           text,
    shift_start             text,
    shift_end               text,
    provides_all            boolean not null default false,
    attendance_status       text not null default 'in' check (attendance_status in ('in', 'break', 'leave')),
    is_active               boolean not null default true,
    sync_version            bigint not null default 1,
    last_modified_by_device text,
    created_at              timestamptz not null default now(),
    updated_at              timestamptz not null default now(),
    deleted_at              timestamptz,
    check (
        (shift_start is null and shift_end is null)
        or (shift_start is not null and shift_end is not null and shift_start <> shift_end)
    )
);

create unique index if not exists idx_staff_code_per_branch
    on public.staff (branch_id, lower(staff_code))
    where staff_code is not null and deleted_at is null;
create index if not exists idx_staff_branch_active
    on public.staff (tenant_id, branch_id, is_active, attendance_status)
    where deleted_at is null;

-- Add FK from owners.staff_id -> staff.id
do $$
begin
    if not exists (
        select 1 from pg_constraint where conname = 'fk_owners_staff_id'
    ) then
        alter table public.owners
            add constraint fk_owners_staff_id
            foreign key (staff_id) references public.staff(id) on delete set null;
    end if;
end $$;

-- -----------------------------------------------------------------------------
-- 7. Service Nodes (Unlimited-depth category/service tree, v1.10 compatible)
-- -----------------------------------------------------------------------------
create table if not exists public.service_nodes (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    parent_id               text references public.service_nodes(id) on delete cascade,
    name                    text not null check (length(trim(name)) > 0),
    has_children            boolean not null default false,
    same_price              boolean not null default false,
    same_visuals            boolean not null default false,
    common_price            integer check (common_price is null or common_price > 0),
    own_price               integer check (own_price is null or own_price > 0),
    time_type               text check (time_type in ('fixed', 'dynamic')),
    duration_min            integer check (duration_min is null or duration_min > 0),
    min_min                 integer check (min_min is null or min_min > 0),
    max_min                 integer check (max_min is null or max_min >= min_min),
    buffer_min              integer not null default 0 check (buffer_min >= 0),
    sort_order              integer not null default 0,
    is_active               boolean not null default true,
    sync_version            bigint not null default 1,
    last_modified_by_device text,
    created_at              timestamptz not null default now(),
    updated_at              timestamptz not null default now(),
    deleted_at              timestamptz,
    check (
        (has_children = true and (same_price = false or common_price is not null))
        or (has_children = false and time_type is not null)
    ),
    check (
        has_children = true
        or (time_type = 'fixed' and duration_min is not null)
        or (time_type = 'dynamic' and min_min is not null and max_min is not null)
    )
);

create unique index if not exists idx_service_nodes_unique_sibling
    on public.service_nodes (branch_id, coalesce(parent_id, '__ROOT__'), lower(trim(name)))
    where is_active = true and deleted_at is null;
create index if not exists idx_service_nodes_branch
    on public.service_nodes (tenant_id, branch_id, parent_id)
    where deleted_at is null;

-- -----------------------------------------------------------------------------
-- 8. Service Node Images (Maps 1:1 to v1.10 `ServiceNodeImage`)
-- -----------------------------------------------------------------------------
create table if not exists public.service_node_images (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    service_node_id         text not null references public.service_nodes(id) on delete cascade,
    source_type             text not null default 'upload' check (source_type in ('upload', 'url')),
    source_url              text,
    storage_path            text, -- Supabase Storage path for v2.0 cloud assets
    cached_base64           text, -- optional offline fallback mirror
    cache_status            text not null default 'cached' check (cache_status in ('cached', 'pending_cache', 'failed')),
    mime_type               text,
    sort_order              integer not null default 0,
    sync_version            bigint not null default 1,
    created_at              timestamptz not null default now(),
    updated_at              timestamptz not null default now()
);

create index if not exists idx_service_node_images_node on public.service_node_images (service_node_id);

-- -----------------------------------------------------------------------------
-- 9. Staff Service Permissions (Leaf-only eligibility pairs)
-- -----------------------------------------------------------------------------
create table if not exists public.staff_service_permissions (
    tenant_id       uuid not null references public.tenants(id) on delete cascade,
    branch_id       text not null references public.branches(id) on delete cascade,
    staff_id        text not null references public.staff(id) on delete cascade,
    service_node_id text not null references public.service_nodes(id) on delete cascade,
    created_at      timestamptz not null default now(),
    primary key (staff_id, service_node_id)
);

create index if not exists idx_perm_branch_service
    on public.staff_service_permissions (tenant_id, branch_id, service_node_id);

-- -----------------------------------------------------------------------------
-- 10. Daily Counters (Per-branch, per-day token sequence)
-- -----------------------------------------------------------------------------
create table if not exists public.daily_counters (
    tenant_id         uuid not null references public.tenants(id) on delete cascade,
    branch_id         text not null references public.branches(id) on delete cascade,
    service_date      text not null, -- YYYY-MM-DD local branch date
    last_token_number integer not null default 0 check (last_token_number >= 0),
    updated_at        timestamptz not null default now(),
    primary key (branch_id, service_date)
);

-- -----------------------------------------------------------------------------
-- 11. Queue Customers (Maps 1:1 to v1.10 `QueueCustomer`)
-- -----------------------------------------------------------------------------
create table if not exists public.queue_customers (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    service_date            text not null, -- YYYY-MM-DD local branch date
    token_number            integer not null check (token_number > 0),
    token_code              text not null,
    name                    text not null check (length(trim(name)) > 0),
    photo_storage_path      text, -- optional Supabase Storage path for v2.0
    photo_base64            text, -- offline tap-to-capture mirror (no biometrics)
    service_node_id         text not null references public.service_nodes(id) on delete restrict,
    preferred_staff_id      text references public.staff(id) on delete set null,
    assigned_staff_id       text references public.staff(id) on delete set null,
    service_selections      jsonb not null default '[]'::jsonb,
    status                  text not null default 'waiting' check (status in ('waiting', 'active', 'buffering', 'on_hold', 'done', 'left')),
    payment_status          text not null default 'unpaid' check (payment_status in ('unpaid', 'paid')),
    subtotal_amount         integer,
    discount_type           text not null default 'none' check (discount_type in ('none', 'fixed', 'percent', 'custom')),
    discount_value          numeric(12, 2) not null default 0,
    discount_amount         integer,
    final_amount            integer,
    payment_method          text check (payment_method in ('cash', 'qr', 'card', 'other')),
    payment_note            text,
    paid_at                 timestamptz,
    registered_at           timestamptz not null,
    started_at              timestamptz,
    completed_at            timestamptz,
    left_at                 timestamptz,
    action_logs             jsonb not null default '[]'::jsonb,
    sync_version            bigint not null default 1,
    last_modified_by_device text,
    updated_at              timestamptz not null default now(),
    deleted_at              timestamptz,
    unique (branch_id, service_date, token_number)
);

create index if not exists idx_queue_branch_date_status
    on public.queue_customers (tenant_id, branch_id, service_date, status, token_number)
    where deleted_at is null;
create index if not exists idx_queue_updated_at
    on public.queue_customers (branch_id, updated_at desc);

-- -----------------------------------------------------------------------------
-- 12. Attendance Logs (Immutable punch history — maps 1:1 to v1.10 `AttendanceLog`)
-- -----------------------------------------------------------------------------
create table if not exists public.attendance_logs (
    id                      text primary key,
    tenant_id               uuid not null references public.tenants(id) on delete cascade,
    branch_id               text not null references public.branches(id) on delete cascade,
    staff_id                text not null references public.staff(id) on delete cascade,
    service_date            text not null, -- YYYY-MM-DD local branch date
    status                  text not null check (status in ('in', 'break', 'leave')),
    previous_status         text check (previous_status in ('in', 'break', 'leave')),
    recorded_at             timestamptz not null,
    source                  text not null default 'staff' check (source in ('staff', 'owner', 'system')),
    note                    text,
    last_modified_by_device text,
    created_at              timestamptz not null default now()
);

create index if not exists idx_attendance_logs_branch_date
    on public.attendance_logs (tenant_id, branch_id, service_date, staff_id, recorded_at desc);

-- -----------------------------------------------------------------------------
-- 13. Auto-bump `updated_at` & `sync_version` Trigger
-- -----------------------------------------------------------------------------
create or replace function public.bump_sync_metadata()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    new.updated_at := now();
    if tg_op = 'UPDATE' then
        new.sync_version := coalesce(old.sync_version, 0) + 1;
    end if;
    return new;
end;
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

do $$
declare
    tbl text;
begin
    foreach tbl in array array[
        'branches', 'owners', 'staff', 'service_nodes',
        'service_node_images', 'queue_customers'
    ] loop
        execute format('drop trigger if exists trg_%I_sync_meta on public.%I', tbl, tbl);
        execute format(
            'create trigger trg_%I_sync_meta before update on public.%I for each row execute function public.bump_sync_metadata()',
            tbl, tbl
        );
    end loop;

    foreach tbl in array array[
        'tenants', 'tenant_memberships', 'devices', 'daily_counters'
    ] loop
        execute format('drop trigger if exists trg_%I_touch_updated on public.%I', tbl, tbl);
        execute format(
            'create trigger trg_%I_touch_updated before update on public.%I for each row execute function public.touch_updated_at()',
            tbl, tbl
        );
    end loop;
end $$;

-- -----------------------------------------------------------------------------
-- 14. RLS Helper Functions (SECURITY DEFINER to avoid recursive RLS lookups)
-- -----------------------------------------------------------------------------
create or replace function public.is_tenant_member(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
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
    select exists (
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
    select exists (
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
    select exists (
        select 1
        from public.tenant_memberships m
        where m.tenant_id = p_tenant_id
          and m.user_id = auth.uid()
          and m.is_active = true
          and m.role in ('owner', 'manager')
          and (m.branch_id is null or m.branch_id = p_branch_id)
    );
$$;

-- Restrict RLS helpers from anonymous RPC exposure
revoke execute on function public.is_tenant_member(uuid) from public, anon;
revoke execute on function public.is_tenant_owner(uuid) from public, anon;
revoke execute on function public.has_branch_access(uuid, text) from public, anon;
revoke execute on function public.has_branch_write_role(uuid, text) from public, anon;
grant execute on function public.is_tenant_member(uuid) to authenticated;
grant execute on function public.is_tenant_owner(uuid) to authenticated;
grant execute on function public.has_branch_access(uuid, text) to authenticated;
grant execute on function public.has_branch_write_role(uuid, text) to authenticated;

-- -----------------------------------------------------------------------------
-- 15. Row Level Security (RLS) Policies — Enabled on EVERY Table
-- -----------------------------------------------------------------------------
alter table public.tenants enable row level security;
alter table public.branches enable row level security;
alter table public.tenant_memberships enable row level security;
alter table public.devices enable row level security;
alter table public.owners enable row level security;
alter table public.staff enable row level security;
alter table public.service_nodes enable row level security;
alter table public.service_node_images enable row level security;
alter table public.staff_service_permissions enable row level security;
alter table public.daily_counters enable row level security;
alter table public.queue_customers enable row level security;
alter table public.attendance_logs enable row level security;

-- Tenants
create policy tenants_select on public.tenants
    for select using (public.is_tenant_member(id));
create policy tenants_insert on public.tenants
    for insert with check (auth.uid() is not null);
create policy tenants_update on public.tenants
    for update using (public.is_tenant_owner(id));

-- Tenant Memberships
create policy memberships_select on public.tenant_memberships
    for select using (user_id = auth.uid() or public.is_tenant_owner(tenant_id));
create policy memberships_manage on public.tenant_memberships
    for all using (public.is_tenant_owner(tenant_id))
    with check (public.is_tenant_owner(tenant_id));

-- Branches
create policy branches_select on public.branches
    for select using (public.has_branch_access(tenant_id, id));
create policy branches_insert on public.branches
    for insert with check (public.is_tenant_owner(tenant_id));
create policy branches_update on public.branches
    for update using (public.has_branch_write_role(tenant_id, id));
create policy branches_delete on public.branches
    for delete using (public.is_tenant_owner(tenant_id));

-- Devices
create policy devices_select on public.devices
    for select using (
        branch_id is null and public.is_tenant_member(tenant_id)
        or branch_id is not null and public.has_branch_access(tenant_id, branch_id)
    );
create policy devices_write on public.devices
    for all using (public.is_tenant_member(tenant_id))
    with check (public.is_tenant_member(tenant_id));

-- Owners
create policy owners_select on public.owners
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy owners_write on public.owners
    for all using (public.is_tenant_owner(tenant_id))
    with check (public.is_tenant_owner(tenant_id));

-- Staff
create policy staff_select on public.staff
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy staff_insert_delete on public.staff
    for insert with check (public.has_branch_write_role(tenant_id, branch_id));
create policy staff_update on public.staff
    for update using (public.has_branch_access(tenant_id, branch_id));
create policy staff_delete on public.staff
    for delete using (public.has_branch_write_role(tenant_id, branch_id));

-- Service Nodes
create policy service_nodes_select on public.service_nodes
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy service_nodes_write on public.service_nodes
    for all using (public.has_branch_write_role(tenant_id, branch_id))
    with check (public.has_branch_write_role(tenant_id, branch_id));

-- Service Node Images
create policy service_node_images_select on public.service_node_images
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy service_node_images_write on public.service_node_images
    for all using (public.has_branch_write_role(tenant_id, branch_id))
    with check (public.has_branch_write_role(tenant_id, branch_id));

-- Staff Service Permissions
create policy staff_permissions_select on public.staff_service_permissions
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy staff_permissions_write on public.staff_service_permissions
    for all using (public.has_branch_write_role(tenant_id, branch_id))
    with check (public.has_branch_write_role(tenant_id, branch_id));

-- Daily Counters (any authenticated branch member/kiosk can increment)
create policy daily_counters_all on public.daily_counters
    for all using (public.has_branch_access(tenant_id, branch_id))
    with check (public.has_branch_access(tenant_id, branch_id));

-- Queue Customers (kiosk, staff, manager, owner in branch can read & mutate)
create policy queue_customers_all on public.queue_customers
    for all using (public.has_branch_access(tenant_id, branch_id))
    with check (public.has_branch_access(tenant_id, branch_id));

-- Attendance Logs (append-only for branch members; owners can read all)
create policy attendance_logs_select on public.attendance_logs
    for select using (public.has_branch_access(tenant_id, branch_id));
create policy attendance_logs_insert on public.attendance_logs
    for insert with check (public.has_branch_access(tenant_id, branch_id));

-- -----------------------------------------------------------------------------
-- 16. Realtime Publication (live sync across kiosk + owner + staff devices)
-- -----------------------------------------------------------------------------
do $$
declare
    tbl text;
begin
    if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
        foreach tbl in array array[
            'queue_customers',
            'daily_counters',
            'staff',
            'attendance_logs',
            'service_nodes',
            'branches'
        ] loop
            begin
                execute format('alter publication supabase_realtime add table public.%I', tbl);
            exception
                when duplicate_object then null;
            end;
        end loop;
    end if;
end $$;

-- =============================================================================
-- KioskKhata v2.2 — Prefixed Tenant IDs, GPS Geofence & Public QR Kiosk RPCs
-- Migration: 20261231000002_v2_2_prefixed_ids_geofence_qr.sql
--
-- Design goals:
--   1. Unique 3-letter `prefix` on `public.tenants` (e.g. `SAL`)
--   2. Exact shop GPS coords + configurable `geofence_radius_m` (default 10m)
--      on `public.branches`
--   3. Globally unique prefixed IDs:
--        - `public.owners.owner_code` (`<PREFIX>-A01`)
--        - `public.staff.staff_code`  (`<PREFIX>-S01`)
--   4. Scoped public RPCs for zero-install Customer QR Kiosk (`/k/<PREFIX>`):
--        - `public.get_public_kiosk_menu(p_prefix)`
--        - `public.create_public_kiosk_ticket(p_prefix, p_customer_name, ...)`
--      Exposes ONLY public catalog + aggregate counts; NEVER other customers'
--      names/photos/tokens or other tenants' data.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Tenants: Unique 3-letter prefix
-- -----------------------------------------------------------------------------
alter table public.tenants
    add column if not exists prefix text;

-- Backfill existing tenants deterministically from name/slug
do $$
declare
    rec record;
    base_pfx text;
    candidate text;
    suffix_idx int;
    letters text := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
begin
    for rec in
        select id, name, slug
        from public.tenants
        where prefix is null or trim(prefix) = ''
        order by created_at asc, id asc
    loop
        base_pfx := upper(regexp_replace(coalesce(nullif(trim(rec.name), ''), rec.slug), '[^A-Za-z]', '', 'g'));
        if length(base_pfx) < 3 then
            base_pfx := rpad(base_pfx, 3, 'X');
        else
            base_pfx := left(base_pfx, 3);
        end if;

        candidate := base_pfx;
        suffix_idx := 0;
        while exists (select 1 from public.tenants where upper(prefix) = candidate and id <> rec.id) loop
            suffix_idx := suffix_idx + 1;
            candidate := left(base_pfx, 2) || substr(letters, ((suffix_idx - 1) % 26) + 1, 1);
            if suffix_idx > 26 then
                candidate := left(base_pfx, 1)
                    || substr(letters, (((suffix_idx - 1) / 26) % 26)::int + 1, 1)
                    || substr(letters, ((suffix_idx - 1) % 26) + 1, 1);
            end if;
        end loop;

        update public.tenants
        set prefix = candidate,
            updated_at = now()
        where id = rec.id;
    end loop;
end $$;

alter table public.tenants
    alter column prefix set not null;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'tenants_prefix_format_chk'
          and conrelid = 'public.tenants'::regclass
    ) then
        alter table public.tenants
            add constraint tenants_prefix_format_chk
            check (prefix ~ '^[A-Z]{3}$');
    end if;
end $$;

create unique index if not exists idx_tenants_prefix_unique
    on public.tenants (upper(prefix));

-- -----------------------------------------------------------------------------
-- 2. Branches: GPS location & geofence radius (default 10m, configurable)
-- -----------------------------------------------------------------------------
alter table public.branches
    add column if not exists latitude double precision,
    add column if not exists longitude double precision,
    add column if not exists geofence_radius_m integer not null default 10;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'branches_latitude_chk'
          and conrelid = 'public.branches'::regclass
    ) then
        alter table public.branches
            add constraint branches_latitude_chk
            check (latitude is null or (latitude >= -90 and latitude <= 90));
    end if;

    if not exists (
        select 1 from pg_constraint
        where conname = 'branches_longitude_chk'
          and conrelid = 'public.branches'::regclass
    ) then
        alter table public.branches
            add constraint branches_longitude_chk
            check (longitude is null or (longitude >= -180 and longitude <= 180));
    end if;

    if not exists (
        select 1 from pg_constraint
        where conname = 'branches_geofence_radius_chk'
          and conrelid = 'public.branches'::regclass
    ) then
        alter table public.branches
            add constraint branches_geofence_radius_chk
            check (geofence_radius_m >= 5 and geofence_radius_m <= 5000);
    end if;
end $$;

-- -----------------------------------------------------------------------------
-- 3. Owners & Staff: Globally unique prefixed codes (<PREFIX>-A01 / -S01)
-- -----------------------------------------------------------------------------
alter table public.owners
    add column if not exists owner_code text;

-- Backfill existing owners without owner_code
do $$
declare
    rec record;
    seq_num int;
begin
    for rec in
        select o.id, o.tenant_id, t.prefix
        from public.owners o
        join public.tenants t on t.id = o.tenant_id
        where o.owner_code is null or trim(o.owner_code) = ''
        order by o.created_at asc, o.id asc
    loop
        seq_num := 1;
        while exists (
            select 1 from public.owners
            where upper(owner_code) = upper(rec.prefix || '-A' || lpad(seq_num::text, 2, '0'))
              and deleted_at is null
        ) loop
            seq_num := seq_num + 1;
        end loop;

        update public.owners
        set owner_code = upper(rec.prefix || '-A' || lpad(seq_num::text, 2, '0')),
            updated_at = now()
        where id = rec.id;
    end loop;
end $$;

create unique index if not exists idx_owners_code_global_unique
    on public.owners (upper(owner_code))
    where owner_code is not null and deleted_at is null;

-- Normalize existing staff_code values to prefixed format if they aren't prefixed yet
do $$
declare
    rec record;
    seq_num int;
    candidate text;
begin
    for rec in
        select s.id, s.tenant_id, s.staff_code, t.prefix
        from public.staff s
        join public.tenants t on t.id = s.tenant_id
        where s.deleted_at is null
          and (
              s.staff_code is null
              or trim(s.staff_code) = ''
              or upper(s.staff_code) !~ ('^' || t.prefix || '-S[0-9]{2,}$')
          )
        order by s.created_at asc, s.id asc
    loop
        seq_num := 1;
        loop
            candidate := upper(rec.prefix || '-S' || lpad(seq_num::text, 2, '0'));
            exit when not exists (
                select 1 from public.staff
                where upper(staff_code) = candidate
                  and deleted_at is null
                  and id <> rec.id
            );
            seq_num := seq_num + 1;
        end loop;

        update public.staff
        set staff_code = candidate,
            updated_at = now()
        where id = rec.id;
    end loop;
end $$;

create unique index if not exists idx_staff_code_global_unique
    on public.staff (upper(staff_code))
    where staff_code is not null and deleted_at is null;

-- -----------------------------------------------------------------------------
-- 4. Scoped Public Customer QR Kiosk RPCs (`/k/<PREFIX>`)
-- -----------------------------------------------------------------------------
create or replace function public.get_public_kiosk_menu(p_prefix text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_prefix text := upper(trim(coalesce(p_prefix, '')));
    v_tenant public.tenants%rowtype;
    v_branch public.branches%rowtype;
    v_today text;
    v_waiting int := 0;
    v_serving int := 0;
    v_services jsonb := '[]'::jsonb;
    v_staff jsonb := '[]'::jsonb;
    v_perms jsonb := '[]'::jsonb;
begin
    if v_prefix !~ '^[A-Z]{3}$' then
        raise exception 'Invalid shop code.';
    end if;

    select * into v_tenant
    from public.tenants
    where upper(prefix) = v_prefix
      and is_active = true
    limit 1;

    if not found then
        raise exception 'Shop not found.';
    end if;

    select * into v_branch
    from public.branches
    where tenant_id = v_tenant.id
      and deleted_at is null
    order by is_live desc, created_at asc
    limit 1;

    if not found then
        raise exception 'Shop branch not configured.';
    end if;

    v_today := to_char(now() at time zone coalesce(v_branch.timezone, 'Asia/Kathmandu'), 'YYYY-MM-DD');

    select
        count(*) filter (where status = 'waiting'),
        count(*) filter (where status = 'serving')
    into v_waiting, v_serving
    from public.queue_customers
    where tenant_id = v_tenant.id
      and branch_id = v_branch.id
      and service_date = v_today
      and deleted_at is null;

    select coalesce(jsonb_agg(jsonb_build_object(
        'id', sn.id,
        'parent_id', sn.parent_id,
        'name', sn.name,
        'description', sn.description,
        'is_leaf', sn.is_leaf,
        'price', sn.price,
        'duration_min_minutes', sn.duration_min_minutes,
        'duration_max_minutes', sn.duration_max_minutes,
        'sort_order', sn.sort_order
    ) order by sn.sort_order asc, sn.name asc), '[]'::jsonb)
    into v_services
    from public.service_nodes sn
    where sn.tenant_id = v_tenant.id
      and sn.branch_id = v_branch.id
      and sn.is_active = true
      and sn.deleted_at is null;

    select coalesce(jsonb_agg(jsonb_build_object(
        'id', st.id,
        'name', st.name,
        'staff_code', st.staff_code,
        'provides_all', st.provides_all,
        'attendance_status', st.attendance_status
    ) order by st.name asc), '[]'::jsonb)
    into v_staff
    from public.staff st
    where st.tenant_id = v_tenant.id
      and st.branch_id = v_branch.id
      and st.is_active = true
      and st.deleted_at is null;

    select coalesce(jsonb_agg(jsonb_build_object(
        'staff_id', p.staff_id,
        'service_node_id', p.service_node_id
    )), '[]'::jsonb)
    into v_perms
    from public.staff_service_permissions p
    join public.staff st on st.id = p.staff_id
    where st.tenant_id = v_tenant.id
      and st.branch_id = v_branch.id
      and st.is_active = true
      and st.deleted_at is null;

    return jsonb_build_object(
        'tenant', jsonb_build_object(
            'id', v_tenant.id,
            'name', v_tenant.name,
            'prefix', v_tenant.prefix
        ),
        'branch', jsonb_build_object(
            'id', v_branch.id,
            'name', v_branch.name,
            'location', v_branch.location,
            'open_time', v_branch.open_time,
            'close_time', v_branch.close_time,
            'off_days', v_branch.off_days,
            'is_live', v_branch.is_live,
            'timezone', v_branch.timezone
        ),
        'services', v_services,
        'staff', v_staff,
        'staff_permissions', v_perms,
        'queue_summary', jsonb_build_object(
            'service_date', v_today,
            'waiting_count', v_waiting,
            'serving_count', v_serving
        )
    );
end;
$$;

create or replace function public.create_public_kiosk_ticket(
    p_prefix text,
    p_customer_name text,
    p_service_node_id text,
    p_preferred_staff_id text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    v_prefix text := upper(trim(coalesce(p_prefix, '')));
    v_name text := trim(coalesce(p_customer_name, ''));
    v_tenant public.tenants%rowtype;
    v_branch public.branches%rowtype;
    v_service public.service_nodes%rowtype;
    v_today text;
    v_next_num int;
    v_token_code text;
    v_customer_id text;
    v_position int;
    v_now timestamptz := now();
begin
    if v_prefix !~ '^[A-Z]{3}$' then
        raise exception 'Invalid shop code.';
    end if;

    if length(v_name) < 1 or length(v_name) > 80 then
        raise exception 'Please enter your name.';
    end if;

    select * into v_tenant
    from public.tenants
    where upper(prefix) = v_prefix
      and is_active = true
    limit 1;

    if not found then
        raise exception 'Shop not found.';
    end if;

    select * into v_branch
    from public.branches
    where tenant_id = v_tenant.id
      and deleted_at is null
    order by is_live desc, created_at asc
    limit 1;

    if not found then
        raise exception 'Shop branch not configured.';
    end if;

    select * into v_service
    from public.service_nodes
    where id = p_service_node_id
      and tenant_id = v_tenant.id
      and branch_id = v_branch.id
      and is_leaf = true
      and is_active = true
      and deleted_at is null
    limit 1;

    if not found then
        raise exception 'Selected service is not available.';
    end if;

    if p_preferred_staff_id is not null and trim(p_preferred_staff_id) <> '' then
        if not exists (
            select 1 from public.staff
            where id = p_preferred_staff_id
              and tenant_id = v_tenant.id
              and branch_id = v_branch.id
              and is_active = true
              and deleted_at is null
        ) then
            raise exception 'Selected staff member is not available.';
        end if;
    end if;

    v_today := to_char(v_now at time zone coalesce(v_branch.timezone, 'Asia/Kathmandu'), 'YYYY-MM-DD');

    insert into public.daily_counters (tenant_id, branch_id, service_date, last_token_number, updated_at)
    values (v_tenant.id, v_branch.id, v_today, 1, v_now)
    on conflict (branch_id, service_date)
    do update set
        last_token_number = public.daily_counters.last_token_number + 1,
        updated_at = v_now
    returning last_token_number into v_next_num;

    v_token_code := 'T-' || lpad(v_next_num::text, 3, '0');
    v_customer_id := 'qr_' || replace(gen_random_uuid()::text, '-', '');

    insert into public.queue_customers (
        id,
        tenant_id,
        branch_id,
        service_date,
        token_number,
        token_code,
        name,
        service_node_id,
        preferred_staff_id,
        status,
        subtotal_amount,
        final_amount,
        service_selections,
        registered_at,
        action_logs,
        updated_at
    ) values (
        v_customer_id,
        v_tenant.id,
        v_branch.id,
        v_today,
        v_next_num,
        v_token_code,
        v_name,
        v_service.id,
        nullif(trim(coalesce(p_preferred_staff_id, '')), ''),
        'waiting',
        coalesce(v_service.price, 0),
        coalesce(v_service.price, 0),
        jsonb_build_array(jsonb_build_object(
            'service_node_id', v_service.id,
            'name', v_service.name,
            'price', coalesce(v_service.price, 0),
            'duration_min_minutes', v_service.duration_min_minutes,
            'duration_max_minutes', v_service.duration_max_minutes
        )),
        v_now,
        jsonb_build_array('qr_kiosk_checkin|' || v_now::text || '|Checked in via public QR kiosk'),
        v_now
    );

    select count(*)
    into v_position
    from public.queue_customers
    where tenant_id = v_tenant.id
      and branch_id = v_branch.id
      and service_date = v_today
      and status = 'waiting'
      and token_number <= v_next_num
      and deleted_at is null;

    return jsonb_build_object(
        'token_number', v_next_num,
        'token_code', v_token_code,
        'customer_name', v_name,
        'service_name', v_service.name,
        'branch_name', v_branch.name,
        'service_date', v_today,
        'position_in_queue', v_position
    );
end;
$$;

revoke all on function public.get_public_kiosk_menu(text) from public;
grant execute on function public.get_public_kiosk_menu(text) to anon, authenticated;

revoke all on function public.create_public_kiosk_ticket(text, text, text, text) from public;
grant execute on function public.create_public_kiosk_ticket(text, text, text, text) to anon, authenticated;

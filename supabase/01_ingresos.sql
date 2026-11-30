-- Seguimiento operativo · COMINVI
-- Módulo Ingresos: tablas, permisos y tiempo real.
-- Pegar completo en Supabase → SQL Editor → Run (una sola vez).

create schema if not exists ingresos;

-- Cada tabla guarda el documento completo en "data" (mismo formato que la app actual).
create table if not exists ingresos.meses (
  id text primary key,                 -- '2026-11'
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists ingresos.dias (
  id text primary key,                 -- '2026-11-28'
  mes text not null,                   -- '2026-11'
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists dias_mes_idx on ingresos.dias (mes);

create table if not exists ingresos.estimaciones (
  id text primary key,                 -- '2026-11-des-e379'
  mes text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists estimaciones_mes_idx on ingresos.estimaciones (mes);

create table if not exists ingresos.retenidos (
  id text primary key,                 -- fecha '2026-11-17'
  mes text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists ingresos.movimientos (
  id text primary key,
  mes text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists ingresos.conciliaciones (
  id text primary key,
  mes text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists ingresos.catalogo (
  id text primary key,                 -- 'obras'
  data jsonb not null,
  updated_at timestamptz not null default now()
);

-- Fecha de actualización automática
create or replace function ingresos.touch() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

do $$
declare t text;
begin
  foreach t in array array['meses','dias','estimaciones','retenidos','movimientos','conciliaciones','catalogo'] loop
    execute format('drop trigger if exists touch_%1$s on ingresos.%1$s', t);
    execute format('create trigger touch_%1$s before update on ingresos.%1$s for each row execute function ingresos.touch()', t);
  end loop;
end $$;

-- Editores: solo los correos de esta lista pueden escribir.
create table if not exists ingresos.editores (
  email text primary key
);

create or replace function ingresos.es_editor() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from ingresos.editores e
    where lower(e.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  )
$$;

-- Permisos: todos leen, solo editores escriben.
grant usage on schema ingresos to anon, authenticated;
grant select on all tables in schema ingresos to anon, authenticated;
grant insert, update, delete on ingresos.meses, ingresos.dias, ingresos.estimaciones, ingresos.retenidos, ingresos.movimientos, ingresos.conciliaciones, ingresos.catalogo to authenticated;
grant execute on function ingresos.es_editor() to anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['meses','dias','estimaciones','retenidos','movimientos','conciliaciones','catalogo'] loop
    execute format('alter table ingresos.%I enable row level security', t);
    execute format('drop policy if exists leer on ingresos.%I', t);
    execute format('create policy leer on ingresos.%I for select to anon, authenticated using (true)', t);
    execute format('drop policy if exists escribir on ingresos.%I', t);
    execute format('create policy escribir on ingresos.%I for all to authenticated using (ingresos.es_editor()) with check (ingresos.es_editor())', t);
  end loop;
end $$;

alter table ingresos.editores enable row level security;
-- (sin políticas: la lista de editores no se puede leer ni modificar desde la página)

-- Tiempo real: quien tenga la página abierta ve los cambios al momento.
do $$
declare t text;
begin
  foreach t in array array['meses','dias','estimaciones','retenidos','movimientos','conciliaciones','catalogo'] loop
    begin
      execute format('alter publication supabase_realtime add table ingresos.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ▼▼ CAMBIA EL CORREO por el de tu usuario de captura ▼▼
insert into ingresos.editores (email) values ('TU_CORREO@ejemplo.com')
on conflict do nothing;

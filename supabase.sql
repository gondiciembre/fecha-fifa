-- Fecha FIFA: pegá todo esto en Supabase → SQL Editor → Run.
-- Antes de correrlo, cambiá CAMBIAME por el código de acceso que elijan.

create extension if not exists pgcrypto;

create table if not exists tournaments (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  players text[] not null,
  base jsonb not null default '{}',
  closed boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists series (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references tournaments(id) on delete cascade,
  a text not null,
  b text not null,
  w text not null check (w in ('a','b','d')),
  created_at timestamptz not null default now()
);

-- Código de acceso guardado hasheado, en una tabla que nadie puede leer desde la app.
create table if not exists app_secret (id int primary key default 1, code_hash text not null);
insert into app_secret (id, code_hash) values (1, crypt('CAMBIAME', gen_salt('bf')))
  on conflict (id) do update set code_hash = excluded.code_hash;

alter table tournaments enable row level security;
alter table series enable row level security;
alter table app_secret enable row level security;

-- Cualquiera con el link puede ver; nadie escribe directo en las tablas.
drop policy if exists "ver torneos" on tournaments;
create policy "ver torneos" on tournaments for select using (true);
drop policy if exists "ver series" on series;
create policy "ver series" on series for select using (true);
grant select on tournaments, series to anon, authenticated;
revoke insert, update, delete on tournaments, series from anon, authenticated;
revoke all on app_secret from anon, authenticated;

-- Las escrituras pasan por funciones que validan el código.
create or replace function check_code(p_code text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not exists (select 1 from app_secret where id = 1 and code_hash = crypt(p_code, code_hash)) then
    raise exception 'codigo_invalido';
  end if;
end $$;

create or replace function verify_code(p_code text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform check_code(p_code); return true;
exception when others then return false;
end $$;

create or replace function add_series(p_code text, p_tournament uuid, p_a text, p_b text, p_w text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare new_id uuid;
begin
  perform check_code(p_code);
  if exists (select 1 from tournaments where id = p_tournament and closed) then raise exception 'torneo_cerrado'; end if;
  insert into series (tournament_id, a, b, w) values (p_tournament, p_a, p_b, p_w) returning id into new_id;
  return new_id;
end $$;

create or replace function delete_series(p_code text, p_id uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin perform check_code(p_code); delete from series where id = p_id; end $$;

create or replace function create_tournament(p_code text, p_name text, p_players text[]) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare new_id uuid;
begin
  perform check_code(p_code);
  insert into tournaments (name, players) values (p_name, p_players) returning id into new_id;
  return new_id;
end $$;

create or replace function set_closed(p_code text, p_id uuid, p_closed boolean) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin perform check_code(p_code); update tournaments set closed = p_closed where id = p_id; end $$;

create or replace function delete_tournament(p_code text, p_id uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin perform check_code(p_code); delete from tournaments where id = p_id; end $$;

revoke execute on function check_code(text) from public, anon, authenticated;
grant execute on function verify_code(text), add_series(text,uuid,text,text,text), delete_series(text,uuid),
  create_tournament(text,text,text[]), set_closed(text,uuid,boolean), delete_tournament(text,uuid) to anon, authenticated;

-- Actualización en vivo: cuando uno carga una serie, el podio cambia en los otros celulares.
do $$ begin
  alter publication supabase_realtime add table tournaments, series;
exception when others then null; end $$;

-- Torneo actual con lo que ya tenían anotado (G-E-P desde el primero de cada par).
insert into tournaments (name, players, base, created_at)
select 'Clausura 2H2026 PS5', array['Fer','Lu','Gonza'],
       '{"Fer|Lu":[11,0,5],"Fer|Gonza":[9,1,6],"Lu|Gonza":[9,0,7]}'::jsonb, '2026-07-01'
where not exists (select 1 from tournaments where name = 'Clausura 2H2026 PS5');

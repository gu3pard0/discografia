-- Discografía: pegar entero en Supabase > SQL Editor y pulsar Run.
-- ANTES: cambia PON-AQUI-TU-CLAVE (una sola vez, abajo del todo) por tu clave: 10 caracteres o más.
-- Solo crea cosas que empiezan por disco_, no toca las tablas que ya tengas.

create table if not exists public.disco_clave  (id int primary key check (id = 1), hash bytea not null);
create table if not exists public.disco_estado (id int primary key check (id = 1), version bigint not null, datos jsonb not null, guardado timestamptz not null default now());
create table if not exists public.disco_copias (id bigint generated always as identity primary key, datos jsonb not null, motivo text not null, guardada timestamptz not null default now());

-- Nadie lee ni escribe las tablas directamente: solo las funciones de abajo, y solo con la clave.
alter table public.disco_clave  enable row level security;
alter table public.disco_estado enable row level security;
alter table public.disco_copias enable row level security;
revoke all on public.disco_clave, public.disco_estado, public.disco_copias from anon, authenticated;

create or replace function public.disco_entrar(clave text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.disco_clave c where c.hash = sha256(convert_to(clave, 'UTF8'))) then
    perform pg_sleep(1);
    raise exception 'CLAVE_INCORRECTA';
  end if;
end $$;

-- guarda una copia y deja solo las 30 últimas
create or replace function public.disco_archivar(d jsonb, m text) returns void
language sql security definer set search_path = '' as $$
  insert into public.disco_copias (datos, motivo) values (d, m);
  delete from public.disco_copias where id not in (select id from public.disco_copias order by id desc limit 30);
$$;

create or replace function public.disco_version(clave text) returns bigint
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return coalesce((select version from public.disco_estado where id = 1), 0);
end $$;

create or replace function public.disco_leer(clave text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return (select jsonb_build_object('version', version, 'datos', datos) from public.disco_estado where id = 1);
end $$;

create or replace function public.disco_guardar(clave text, base bigint, nuevos jsonb, forzar boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare actual public.disco_estado%rowtype;
begin
  perform public.disco_entrar(clave);
  perform pg_advisory_xact_lock(hashtext('disco_estado'));
  select * into actual from public.disco_estado where id = 1;
  if not found then
    insert into public.disco_estado (id, version, datos) values (1, 1, nuevos);
    return jsonb_build_object('ok', true, 'version', 1);
  end if;
  if actual.version <> base and not forzar then
    return jsonb_build_object('ok', false, 'version', actual.version);
  end if;
  -- antes de pisar: una copia al día, y siempre si se fuerza
  if forzar or not exists (select 1 from public.disco_copias where motivo = 'diaria' and guardada::date = now()::date) then
    perform public.disco_archivar(actual.datos, case when forzar then 'sustituida' else 'diaria' end);
  end if;
  update public.disco_estado set version = actual.version + 1, datos = nuevos, guardado = now() where id = 1;
  return jsonb_build_object('ok', true, 'version', actual.version + 1);
end $$;

create or replace function public.disco_apartar(clave text, d jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  perform public.disco_archivar(d, 'descartada');
end $$;

create or replace function public.disco_lista(clave text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'guardada', guardada, 'motivo', motivo) order by id desc) from public.disco_copias), '[]'::jsonb);
end $$;

create or replace function public.disco_copia(clave text, cual bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return (select datos from public.disco_copias where id = cual);
end $$;

revoke execute on function public.disco_entrar(text), public.disco_archivar(jsonb, text) from public, anon, authenticated;
grant execute on function public.disco_version(text), public.disco_leer(text), public.disco_guardar(text, bigint, jsonb, boolean),
  public.disco_apartar(text, jsonb), public.disco_lista(text), public.disco_copia(text, bigint) to anon, authenticated;

-- Imágenes aparte: cada portada se sube una sola vez y los guardados pesan muy poco.
create table if not exists public.disco_img (id text primary key, dato text not null);
alter table public.disco_img alter column dato set storage external;
alter table public.disco_img enable row level security;
revoke all on public.disco_img from anon, authenticated;

create or replace function public.disco_img_ids(clave text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return coalesce((select jsonb_agg(id) from public.disco_img), '[]'::jsonb);
end $$;

create or replace function public.disco_img_subir(clave text, cual text, dato text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  insert into public.disco_img values (cual, disco_img_subir.dato) on conflict (id) do nothing;
end $$;

create or replace function public.disco_img_leer(clave text, cuales text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform public.disco_entrar(clave);
  return coalesce((select jsonb_object_agg(id, dato) from public.disco_img where id = any(cuales)), '{}'::jsonb);
end $$;

grant execute on function public.disco_img_ids(text), public.disco_img_subir(text, text, text), public.disco_img_leer(text, text[]) to anon, authenticated;

-- Modo lectura: sin clave se puede VER lo guardado, no cambiarlo. Las copias antiguas siguen siendo privadas.
create or replace function public.disco_publico() returns jsonb
language sql security definer set search_path = '' as $$
  select jsonb_build_object('datos', datos) from public.disco_estado where id = 1;
$$;

create or replace function public.disco_publico_img(cuales text[]) returns jsonb
language sql security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(i.id, i.dato), '{}'::jsonb)
  from public.disco_img i, public.disco_estado e
  where i.id = any(cuales) and e.id = 1 and position(i.id in e.datos::text) > 0;
$$;

grant execute on function public.disco_publico(), public.disco_publico_img(text[]) to anon, authenticated;

-- TU CLAVE (cambia solo el texto entre comillas de la primera línea)
do $$
declare mi_clave text := 'PON-AQUI-TU-CLAVE';
begin
  if mi_clave like 'PON-AQUI%' or length(mi_clave) < 10 then
    raise exception 'Cambia la clave antes de ejecutar (10 caracteres o más)';
  end if;
  insert into public.disco_clave values (1, sha256(convert_to(mi_clave, 'UTF8')))
  on conflict (id) do update set hash = excluded.hash;
end $$;

notify pgrst, 'reload schema';

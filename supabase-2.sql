-- Discografía, paso 2: pegar entero en Supabase > SQL Editor y pulsar Run. No hay que cambiar nada.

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

notify pgrst, 'reload schema';

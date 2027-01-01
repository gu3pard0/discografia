-- Discografía, paso 3: pegar entero en Supabase > SQL Editor y pulsar Run. No hay que cambiar nada.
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

notify pgrst, 'reload schema';

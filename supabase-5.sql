-- El modo lectura no recibe las notas privadas (quién es cada compositor o productor en el juego).
-- Ejecuta todo en el SQL Editor de Supabase, una sola vez.
create or replace function public.disco_sin_notas(j jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select case jsonb_typeof(j)
    when 'object' then coalesce((select jsonb_object_agg(e.key, public.disco_sin_notas(e.value)) from jsonb_each(j) e where e.key <> 'enJuego'), '{}'::jsonb)
    when 'array' then coalesce((select jsonb_agg(public.disco_sin_notas(a.value) order by a.n) from jsonb_array_elements(j) with ordinality a(value, n)), '[]'::jsonb)
    else j
  end;
$$;

create or replace function public.disco_publico() returns jsonb
language sql security definer set search_path = '' as $$
  select jsonb_build_object('datos', public.disco_sin_notas(datos)) from public.disco_estado where id = 1;
$$;

grant execute on function public.disco_publico() to anon, authenticated;
notify pgrst, 'reload schema';

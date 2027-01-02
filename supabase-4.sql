-- Envío automático de fallos a las issues de GitHub.
-- 1) Crea el token en GitHub: Settings > Developer settings > Personal access tokens > Fine-grained tokens.
--    Repository access: Only select repositories > discografia. Permissions: Issues > Read and write.
-- 2) Pégalo abajo en lugar de PEGA-AQUI-EL-TOKEN y ejecuta todo en el SQL Editor de Supabase.
--    El token queda cifrado en tu base de datos. No lo escribas en ningún otro sitio.

create extension if not exists http with schema extensions;

do $$
declare mi_token text := 'PEGA-AQUI-EL-TOKEN';
begin
  if mi_token like 'PEGA-AQUI%' then
    raise exception 'Pega tu token de GitHub antes de ejecutar';
  end if;
  delete from vault.secrets where name = 'disco_github';
  perform vault.create_secret(mi_token, 'disco_github');
end $$;

create or replace function public.disco_reportar(clave text, titulo text, cuerpo text) returns jsonb
language plpgsql security definer set search_path = '' set statement_timeout = '15s' as $$
declare token text; r extensions.http_response;
begin
  perform public.disco_entrar(clave);
  select decrypted_secret into token from vault.decrypted_secrets where name = 'disco_github';
  if token is null then raise exception 'SIN_TOKEN'; end if;
  select * into r from extensions.http((
    'POST', 'https://api.github.com/repos/gu3pard0/discografia/issues',
    array[extensions.http_header('Authorization', 'Bearer ' || token),
          extensions.http_header('User-Agent', 'discografia'),
          extensions.http_header('Accept', 'application/vnd.github+json')],
    'application/json',
    jsonb_build_object('title', left(titulo, 200), 'body', left(cuerpo, 6000))::text
  )::extensions.http_request);
  if r.status <> 201 then raise exception 'GITHUB_%', r.status; end if;
  return jsonb_build_object('numero', (r.content::jsonb) -> 'number');
end $$;

revoke execute on function public.disco_reportar(text, text, text) from public;
grant execute on function public.disco_reportar(text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';

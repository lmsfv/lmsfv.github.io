-- Respaldo de la base ANTES de correr 2026-12-11_chequera.sql y 2026-12-11_equipos_ofertas.sql.
-- Copia los datos (documentos y perfiles) y las definiciones actuales (funciones, políticas y triggers)
-- en el esquema "respaldo", que la app y la API no ven. No cambia nada de lo que usa la Liga.
create schema if not exists respaldo;
revoke all on schema respaldo from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then execute 'revoke all on schema respaldo from anon'; end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then execute 'revoke all on schema respaldo from authenticated'; end if;
end $$;
create table if not exists respaldo.documentos_20261211 as select * from public.documentos;
create table if not exists respaldo.perfiles_20261211 as select * from public.perfiles;
create table if not exists respaldo.definiciones_20261211 as
  select 'funcion'::text as tipo, p.proname::text as nombre, pg_get_functiondef(p.oid) as definicion
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prokind = 'f'
  union all
  select 'politica', tablename || '.' || policyname,
         format('create policy %I on %I.%I as %s for %s using (%s)%s;', policyname, schemaname, tablename, permissive, cmd,
                coalesce(qual, 'true'), case when with_check is not null then ' with check (' || with_check || ')' else '' end)
    from pg_policies where schemaname = 'public'
  union all
  select 'trigger', c.relname || '.' || t.tgname, pg_get_triggerdef(t.oid)
    from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and not t.tgisinternal;
select (select count(*) from respaldo.documentos_20261211) as documentos,
       (select count(*) from respaldo.perfiles_20261211) as perfiles,
       (select count(*) from respaldo.definiciones_20261211) as definiciones;

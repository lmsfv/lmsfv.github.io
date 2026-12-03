-- Portal de delegados: reportes de pago (col = 'pagos') y bucket privado de comprobantes.
-- Ejecutar en el SQL Editor del proyecto (ya aplicado el 2026-12-03). Idempotente.

-- Lectura: el delegado ve, además de lo general, los movimientos y los pagos de su equipo.
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores')
        or (col in ('movimientos','pagos') and data->>'equipoId' = public.mi_equipo())
  ))
);
-- El delegado solo puede crear reportes de pago de su equipo, siempre en estado 'pendiente'...
drop policy if exists pagos_delegado_insertar on public.documentos;
create policy pagos_delegado_insertar on public.documentos for insert with check (
  public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente'
);
-- ...y anular los suyos mientras sigan pendientes. Validar o rechazar es del Tesorero (admin/operador).
drop policy if exists pagos_delegado_actualizar on public.documentos;
create policy pagos_delegado_actualizar on public.documentos for update
  using (public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente')
  with check (public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' in ('pendiente','anulado'));

-- Bucket privado para las fotos/PDF de los comprobantes: carpeta = id del equipo.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comprobantes', 'comprobantes', false, 6291456, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;
drop policy if exists comprobantes_subir on storage.objects;
create policy comprobantes_subir on storage.objects for insert to authenticated with check (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_actualizar on storage.objects;
create policy comprobantes_actualizar on storage.objects for update to authenticated using (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_ver on storage.objects;
create policy comprobantes_ver on storage.objects for select to authenticated using (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador','consulta') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_borrar on storage.objects;
create policy comprobantes_borrar on storage.objects for delete to authenticated using (bucket_id = 'comprobantes' and public.mi_rol() = 'admin');

select 'politicas' as tipo, policyname as nombre from pg_policies where schemaname in ('public','storage') and policyname like '%pago%' or policyname like 'comprobantes%'
union all select 'bucket', id from storage.buckets where id = 'comprobantes' order by 1,2;

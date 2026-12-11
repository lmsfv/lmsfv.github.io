-- Volver la base al estado del 11-dic-2026, antes de la chequera, el usuario único por equipo y las propuestas.
-- Úsese solo si se vuelve a publicar la copia de la app (rama respaldo-2026-12-11).
-- Requiere que antes se haya corrido 2026-12-11_respaldo.sql.
drop trigger if exists aplicar_oferta_trg on public.documentos;
drop trigger if exists validar_chequera_trg on public.documentos;
drop trigger if exists un_usuario_por_equipo_trg on public.perfiles;
drop policy if exists ofertas_equipo_decidir on public.documentos;
drop index if exists public.cheques_numero_unico;
-- Funciones y políticas tal como estaban (puede_escribir y documentos_leer)
do $$ declare d text; begin
  select definicion into d from respaldo.definiciones_20261211 where tipo = 'funcion' and nombre = 'puede_escribir';
  if d is not null then execute d; end if;
  select definicion into d from respaldo.definiciones_20261211 where tipo = 'politica' and nombre = 'documentos.documentos_leer';
  if d is not null then execute 'drop policy if exists documentos_leer on public.documentos'; execute d; end if;
end $$;
-- Los datos NO se tocan: lo registrado después (cheques, propuestas) queda guardado y la app vieja no lo muestra.
-- Solo si hiciera falta volver también los datos a como estaban (se pierde lo registrado después):
--   truncate public.documentos; insert into public.documentos select * from respaldo.documentos_20261211;

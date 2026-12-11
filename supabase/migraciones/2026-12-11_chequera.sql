-- Chequera: único medio para que el dinero salga de la cuenta de la Liga.
-- Colecciones nuevas: 'chequeras' (talonarios) y 'cheques'. Todo egreso ('gastos') nace de un cheque,
-- salvo la reversión de un cheque anulado y la nota de débito del banco (solo administrador).
-- Ejecutar en el SQL Editor del proyecto. Idempotente. (Ya incluido en schema.sql para proyectos nuevos.)

-- 1) Quién escribe: Tesorería registra talonarios y cheques (las firmas las registra solo el administrador; ver trigger).
create or replace function public.puede_escribir(p_col text, p_data jsonb)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare r text := public.mi_rol(); eq text := public.mi_equipo();
begin
  if r = 'admin' then return true; end if;
  if r = 'operador' then return p_col <> 'config'; end if;
  return case p_col
    when 'bitacora'    then r in ('secretaria','tesoreria','disciplina','delegado')
    when 'equipos'     then r = 'secretaria'
    when 'actas'       then r = 'secretaria'
    when 'partidos'    then r = 'secretaria'
    when 'jornadas'    then r = 'secretaria'
    when 'jugadores'   then r in ('secretaria','disciplina')
    when 'sanciones'   then r = 'disciplina' or (r = 'secretaria' and p_data->>'origen' = 'acta')
    when 'movimientos' then r = 'tesoreria' or (r in ('secretaria','disciplina') and p_data->>'origen' = 'auto')
    when 'gastos'      then r = 'tesoreria'
    when 'chequeras'   then r = 'tesoreria'
    when 'cheques'     then r = 'tesoreria'
    when 'contadores'  then r = 'tesoreria'
    when 'pagos'       then r = 'tesoreria' or (eq is not null and eq <> '' and p_data->>'equipoId' = eq)
    else false end;
end $$;

-- 2) Reglas de la chequera en la base (valen para todos los usuarios de la app; el SQL Editor queda libre para mantenimiento).
create or replace function public.validar_chequera()
returns trigger language plpgsql security definer set search_path = public as $$
declare r text := public.mi_rol(); o text; n text;
begin
  if auth.uid() is null then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if old.col in ('cheques','chequeras','gastos') then raise exception 'Los cheques, talonarios y egresos no se borran: se anulan'; end if;
    return old;
  end if;
  if new.col = 'gastos' and tg_op = 'INSERT' then
    if coalesce(new.data->>'chequeId','') = '' and coalesce(new.data->>'reversaDe','') = ''
       and not (coalesce(new.data->>'notaDebito','') = 'true' and r = 'admin') then
      raise exception 'El dinero solo sale de la cuenta por cheque: emití el cheque en Tesorería → Chequera';
    end if;
  end if;
  if new.col = 'gastos' and tg_op = 'UPDATE' then
    if (new.data->'monto') is distinct from (old.data->'monto') or (new.data->>'fecha') is distinct from (old.data->>'fecha')
       or (new.data->>'chequeId') is distinct from (old.data->>'chequeId') then
      raise exception 'Un egreso registrado no se modifica: se anula y se emite otro cheque';
    end if;
  end if;
  if new.col = 'cheques' then
    if tg_op = 'INSERT' then
      if not (new.data->>'estado' = 'por_firmar' or (new.data->>'estado' = 'anulado' and coalesce((new.data->>'monto')::numeric,0) = 0)) then
        raise exception 'Un cheque nuevo queda por firmar';
      end if;
      return new;
    end if;
    if (new.data->>'numero') is distinct from (old.data->>'numero') or (new.data->>'chequeraId') is distinct from (old.data->>'chequeraId')
       or (new.data->'monto') is distinct from (old.data->'monto') or (new.data->>'beneficiario') is distinct from (old.data->>'beneficiario')
       or (new.data->>'fecha') is distinct from (old.data->>'fecha') or (new.data->>'concepto') is distinct from (old.data->>'concepto') then
      raise exception 'Los datos de un cheque emitido no se cambian: se anula y se emite otro';
    end if;
    o := old.data->>'estado'; n := new.data->>'estado';
    if o <> n then
      if not ((o = 'por_firmar' and n in ('firmado','anulado')) or (o = 'firmado' and n in ('entregado','anulado'))
              or (o = 'entregado' and n in ('cobrado','anulado'))) then
        raise exception 'Cambio de estado del cheque no permitido (% → %)', o, n;
      end if;
      if n = 'firmado' and r <> 'admin' then raise exception 'Las firmas del cheque las registra el administrador (Junta Directiva)'; end if;
    elsif o in ('anulado','cobrado') and new.data is distinct from old.data then
      raise exception 'Un cheque % ya no se modifica', o;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists validar_chequera_trg on public.documentos;
create trigger validar_chequera_trg before insert or update or delete on public.documentos
  for each row execute function public.validar_chequera();

-- 3) Un número de cheque no se repite dentro del mismo talonario.
create unique index if not exists cheques_numero_unico on public.documentos ((data->>'chequeraId'), (data->>'numero')) where col = 'cheques';

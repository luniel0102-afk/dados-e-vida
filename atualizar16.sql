-- Dados e Vida · atualizar16.sql
-- Permite ao Mestre escolher, por personagem dele na batalha, controle manual ou IA.
-- A IA continua usando declarar(), que já valida a autorização do Mestre.

create or replace function public.definir_ia_combate(
  c bigint,
  participante integer,
  habilitada boolean
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  x public.combates;
  ps jsonb;
  p jsonb;
begin
  select * into x
  from public.combates
  where id = c and not feito
  for update;

  if not found then
    raise exception 'Esse combate já terminou';
  end if;

  if not eh_mestre(x.sala) then
    raise exception 'Só o Mestre pode mudar o modo de controle';
  end if;

  ps := x.estado->'ps';
  if participante is null or participante < 0 or participante >= jsonb_array_length(ps) then
    raise exception 'Personagem inválido';
  end if;

  p := ps->participante;
  if coalesce(p->>'dono', '') <> auth.uid()::text then
    raise exception 'A IA só pode controlar fichas pertencentes ao Mestre';
  end if;

  if coalesce(p->>'st', '') = 'morto' then
    raise exception 'Esse personagem está fora de combate';
  end if;

  ps := jsonb_set(ps, array[participante::text, 'ia'], to_jsonb(coalesce(habilitada, false)), true);
  update public.combates
  set estado = jsonb_set(x.estado, '{ps}', ps, true)
  where id = c;
end;
$$;

revoke all on function public.definir_ia_combate(bigint, integer, boolean) from public, anon;
grant execute on function public.definir_ia_combate(bigint, integer, boolean) to authenticated;

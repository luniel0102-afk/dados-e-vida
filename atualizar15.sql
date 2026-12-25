create or replace function muda_hp(s uuid,c text,delta int) returns text language plpgsql security definer set search_path=public as $$
declare v jsonb; m int; h int;
begin
 select valor into v from docs where sala=s and chave=c for update;
 if v is null then return 'morto'; end if;
 m:=greatest(1,num(v,'hpx',60)); h:=greatest(0,least(m,num(v,'hpc',m)+delta));
 if delta<>0 then update docs set valor=v||jsonb_build_object('hpc',h::text) where sala=s and chave=c; end if;
 return case when h=0 then 'morto' when h*4<=m then 'morrendo' when h<m then 'ferido' else 'bem' end;
end $$;
revoke execute on function muda_hp(uuid,text,int) from public,anon,authenticated;

create or replace function criar_combate(s uuid,parts jsonb,dano int) returns void language plpgsql security definer set search_path=public as $$
declare p jsonb; r docs; ps jsonb:='[]'; vistos text[]:='{}';
begin
 if not eh_mestre(s) then raise exception 'Só o mestre cria combates'; end if;
 perform set_config('app.rpc','1',true);
 perform 1 from salas where id=s for update;
 for p in select * from jsonb_array_elements(parts) loop
  select * into r from docs where sala=s and chave=p->>'k' and chave like 'ficha%';
  continue when not found or p->>'k'=any(vistos) or coalesce(p->>'l','') not in('a','b') or muda_hp(s,p->>'k',0)='morto';
  vistos:=vistos||r.chave;
  ps:=ps||jsonb_build_object('k',r.chave,'n',coalesce(r.valor->>'nome','?'),'l',p->>'l','dono',r.dono,'m',coalesce((r.valor->>'monstro')::boolean,false),'st',muda_hp(s,r.chave,0),'s',(r.valor->>'sprite')::int);
 end loop;
 if not (ps @> '[{"l":"a"}]' and ps @> '[{"l":"b"}]') then raise exception 'Cada lado precisa de alguém vivo'; end if;
 update combates set feito=true where sala=s and not feito;
 insert into combates(sala,estado) values(s,jsonb_build_object('ps',ps,'vez',0,'cen',parts->0->>'cen','restam',1,'dano',greatest(2,dano)));
end $$;

create or replace function declarar(c bigint,acao text,alvos jsonb,h int) returns void language plpgsql security definer set search_path=public as $$
declare x combates; p jsonb; v jsonb; mestre boolean; n int;
begin
 select * into x from combates where id=c and not feito for update;
 if not found then raise exception 'Esse combate já terminou'; end if;
 mestre:=eh_mestre(x.sala);
 p:=x.estado->'ps'->(x.estado->>'vez')::int;
 if p is null or not (mestre or (p->>'dono'=auth.uid()::text and eh_membro(x.sala))) then raise exception 'Não é a sua vez'; end if;
 if jsonb_typeof(x.estado->'pend')='object' then raise exception 'Já existe uma ação esperando o mestre'; end if;
 if acao not in('atacar','defender','desviar','contra','habilidade','item','pular') then raise exception 'Ação inválida'; end if;
 if acao in('habilidade','item') and (h is null or h not between 0 and 2) then raise exception 'Escolha inválida'; end if;
 select coalesce(jsonb_agg(distinct i),'[]') into alvos from (select value::int i from jsonb_array_elements_text(coalesce(alvos,'[]'))) t where i>=0 and i<jsonb_array_length(x.estado->'ps');
 n:=jsonb_array_length(alvos);
 if acao='atacar' and (n<1 or (n>1 and not mestre)) then raise exception 'Escolha um alvo'; end if;
 if acao='habilidade' and not mestre then
  select valor into v from docs where sala=x.sala and chave=p->>'k';
  if n>greatest(1,num(v,'alv'||h,1)) then raise exception 'Alvos demais'; end if;
 end if;
 update combates set estado=estado||jsonb_build_object('pend',jsonb_build_object('acao',acao,'alvos',alvos,'h',h,'mestre',mestre)) where id=c;
end $$;

-- a função atual vira interna; a nova confere mortos e o fim do combate em volta dela
do $m$ begin
 if to_regprocedure('public.revelar_interno(bigint)') is null then alter function revelar(bigint) rename to revelar_interno; end if;
end $m$;
revoke execute on function revelar_interno(bigint) from public,anon,authenticated;

create or replace function acerta_combate(c bigint) returns void language plpgsql security definer set search_path=public as $$
declare x combates; ps jsonb; i int; n int; vez int; va boolean; vb boolean;
begin
 select * into x from combates where id=c and not feito for update;
 if not found then return; end if;
 ps:=x.estado->'ps'; n:=jsonb_array_length(ps); vez:=(x.estado->>'vez')::int;
 for i in 0..n-1 loop ps:=jsonb_set(ps,array[i::text,'st'],to_jsonb(muda_hp(x.sala,ps->i->>'k',0))); end loop;
 select coalesce(bool_or(e->>'l'='a' and e->>'st'<>'morto'),false),coalesce(bool_or(e->>'l'='b' and e->>'st'<>'morto'),false) into va,vb from jsonb_array_elements(ps) e;
 if not (va and vb) then
  update combates set feito=true,estado=x.estado||jsonb_build_object('ps',ps,'pend',null) where id=c;
  insert into msgs(sala,nome,texto,tipo) values(x.sala,'Combate',case when va then 'O lado A venceu!' when vb then 'O lado B venceu!' else 'Ninguém sobrou de pé.' end,'log');
  return;
 end if;
 if ps->vez->>'st'='morto' then
  for i in 1..n loop vez:=(vez+1)%n; exit when ps->vez->>'st'<>'morto'; end loop;
  update combates set estado=x.estado||jsonb_build_object('ps',ps,'vez',vez,'restam',1,'pend',null) where id=c;
 else update combates set estado=x.estado||jsonb_build_object('ps',ps) where id=c; end if;
end $$;
revoke execute on function acerta_combate(bigint) from public,anon,authenticated;

create or replace function revelar(c bigint) returns void language plpgsql security definer set search_path=public as $$
declare x combates; v0 text;
begin
 select * into x from combates where id=c and not feito for update;
 if not found or not eh_mestre(x.sala) or jsonb_typeof(x.estado->'pend') is distinct from 'object' then return; end if;
 perform set_config('app.rpc','1',true);
 v0:=x.estado->>'vez';
 perform acerta_combate(c);
 if exists(select 1 from combates where id=c and not feito and estado->>'vez'=v0 and jsonb_typeof(estado->'pend')='object') then
  perform revelar_interno(c);
  perform acerta_combate(c);
 end if;
end $$;

create or replace function criar_sala(c text) returns uuid language plpgsql security definer set search_path=public as $$
declare s uuid; begin
if auth.uid() is null or length(trim(coalesce(c,'')))<3 then raise exception 'Código precisa de 3 letras ou mais'; end if;
insert into salas(codigo) values(upper(trim(c))) returning id into s; return s; end $$;

-- defender, desviar e contra-atacar passam a gastar a ação
do $m$ declare f text:=pg_get_functiondef('public.revelar_interno(bigint)'::regprocedure); a text:=$a$' se preparou: '||a;$a$;
begin
 if position(a||' restam:=restam-1;' in f)=0 then
  if position(a in f)=0 then raise exception 'revelar diferente do esperado: nada foi alterado'; end if;
  execute replace(f,a,a||' restam:=restam-1;');
 end if;
end $m$;

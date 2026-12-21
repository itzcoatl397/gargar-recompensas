-- QR de premio fijo: el mismo código por premio hasta que se use (sin borrar códigos anteriores)
create or replace function public.cuenta_generar_canje(p_clave text, p_premio_id bigint)
returns jsonb language plpgsql security definer set search_path = public, extensions as $f$
declare c clientes; p premios; k canje_codigos; cod text; abc text := '23456789ABCDEFGHJKMNPQRSTUVWXYZ'; b bytea;
begin
  if coalesce(length(p_clave), 0) < 16 then raise exception 'Link no válido' using errcode = '28000'; end if;
  select * into c from clientes where clave = p_clave;
  if c.id is null then raise exception 'Tu sesión venció. Pide tu link otra vez.' using errcode = '28000'; end if;
  select * into p from premios where id = p_premio_id;
  if p.id is not null and not premio_disponible(p, c.id) then p := null; end if;
  if p.id is null then raise exception 'Ese premio ya no está disponible'; end if;
  if c.puntos < p.puntos then raise exception 'Te faltan % puntos para este premio', p.puntos - c.puntos; end if;
  -- Si ya tiene un código sin usar para este premio, se le da el mismo
  select * into k from canje_codigos where cliente_id = c.id and premio_id = p.id and usado is null order by expira desc limit 1;
  if k.codigo is not null then
    if k.expira < now() + interval '30 days' then update canje_codigos set expira = now() + interval '365 days' where codigo = k.codigo returning * into k; end if;
  else
    loop
      b := gen_random_bytes(8); cod := '';
      for i in 0..7 loop cod := cod || substr(abc, (get_byte(b, i) % 31) + 1, 1); end loop;
      exit when not exists (select 1 from canje_codigos where codigo = cod);
    end loop;
    insert into canje_codigos (codigo, cliente_id, premio_id, expira) values (cod, c.id, p.id, now() + interval '365 days') returning * into k;
  end if;
  return jsonb_build_object('codigo', k.codigo, 'qr', 'GGPREMIO:' || k.codigo, 'premio', p.nombre, 'puntos', p.puntos, 'expira', k.expira, 'fijo', true);
end $f$;

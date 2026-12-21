-- Tarjeta fija por cliente (para Google Wallet). Solo identifica y suma puntos; NO sirve para canjear premios.
create table if not exists public.cliente_tarjeta (
  codigo text primary key,
  cliente_id uuid not null unique references public.clientes(id) on delete cascade,
  creado timestamptz not null default now()
);
alter table public.cliente_tarjeta enable row level security;
revoke all on table public.cliente_tarjeta from anon, authenticated;

insert into config (clave, valor, nota) values
  ('wallet_google', '0', '1 = mostrar el botón "Agregar a Google Wallet" en Mi QR')
  on conflict (clave) do nothing;

-- Devuelve (o crea) la tarjeta del cliente
create or replace function public.cuenta_tarjeta(p_clave text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $f$
declare c clientes; t cliente_tarjeta; cod text; abc text := '23456789ABCDEFGHJKMNPQRSTUVWXYZ'; b bytea;
begin
  if coalesce(length(p_clave), 0) < 16 then raise exception 'Link no válido' using errcode = '28000'; end if;
  select * into c from clientes where clave = p_clave;
  if c.id is null then raise exception 'Tu sesión venció. Pide tu link otra vez.' using errcode = '28000'; end if;
  select * into t from cliente_tarjeta where cliente_id = c.id;
  if t.codigo is null then
    loop
      b := gen_random_bytes(10); cod := '';
      for i in 0..9 loop cod := cod || substr(abc, 1 + (get_byte(b, i) % length(abc)), 1); end loop;
      exit when not exists (select 1 from cliente_tarjeta where codigo = cod);
    end loop;
    insert into cliente_tarjeta (codigo, cliente_id) values (cod, c.id) returning * into t;
  end if;
  return jsonb_build_object('codigo', t.codigo, 'qr', 'GGTARJETA' || t.codigo, 'nombre', c.nombre, 'puntos', c.puntos,
    'meta', cfg('meta_puntos')::int, 'google', coalesce(cfg('wallet_google'), '0') = '1');
end $f$;

-- La caja acepta el QR de la app (cambia cada 15 min) y el de la tarjeta (fijo)
create or replace function public.pos_cliente_qr(p_codigo text)
returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare cod text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')); c clientes; q cliente_qr; cid uuid; ped text;
begin
  if not pos_es_staff() then raise exception 'Usuario no autorizado para el POS' using errcode = '42501'; end if;
  if cod like 'GGTARJETA%' then
    select cliente_id into cid from cliente_tarjeta where codigo = substr(cod, 10);
    if cid is null then return jsonb_build_object('ok', false, 'motivo', 'Tarjeta no encontrada'); end if;
  else
    if cod like 'GGCLIENTE%' then cod := substr(cod, 10); end if;
    select * into q from cliente_qr where codigo = cod;
    if q.codigo is null then return jsonb_build_object('ok', false, 'motivo', 'Código de cliente no encontrado'); end if;
    if q.expira < now() then return jsonb_build_object('ok', false, 'motivo', 'Este QR ya venció: pide al cliente que lo actualice en su app'); end if;
    cid := q.cliente_id;
  end if;
  select * into c from clientes where id = cid;
  select codigo into ped from pedidos where cliente_id = c.id and estado = 'pendiente' and (expira is null or expira > now()) order by creado desc limit 1;
  return resumen_cliente(c) || jsonb_build_object('ok', true, 'nombre_completo', c.nombre, 'whatsapp', c.whatsapp, 'pedido', ped);
end $f$;

revoke all on function public.cuenta_tarjeta(text) from public;
grant execute on function public.cuenta_tarjeta(text) to anon, authenticated;
revoke all on function public.pos_cliente_qr(text) from public, anon;
grant execute on function public.pos_cliente_qr(text) to authenticated;

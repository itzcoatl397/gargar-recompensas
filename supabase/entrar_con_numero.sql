-- Entrar con el número: si está registrado entra directo (sesión sin premios).
-- Para canjear premios se sigue pidiendo el link de WhatsApp (clave completa). No se borra nada.
create table if not exists public.cliente_sesion (
  token text primary key,
  cliente_id uuid not null unique references public.clientes(id) on delete cascade,
  creado timestamptz not null default now()
);
alter table public.cliente_sesion enable row level security;
revoke all on table public.cliente_sesion from anon, authenticated;

create or replace function public.cliente_de_sesion(p_token text)
returns uuid language sql stable security definer set search_path = public as $f$
  select cliente_id from cliente_sesion where token = p_token and length(coalesce(p_token, '')) >= 16
$f$;
revoke all on function public.cliente_de_sesion(text) from public, anon, authenticated;

-- Escribe su WhatsApp: si existe, recibe su sesión; si no, se manda a registrarse
create or replace function public.entrar_con_numero(p_whatsapp text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $f$
declare c clientes; wa text := norm_wa(p_whatsapp); t text;
begin
  if wa is null then raise exception 'Escribe un WhatsApp válido (10 dígitos)'; end if;
  select * into c from clientes where whatsapp = wa;
  if c.id is null then return jsonb_build_object('registrado', false); end if;
  select token into t from cliente_sesion where cliente_id = c.id;
  if t is null then
    t := 'S' || encode(gen_random_bytes(24), 'hex');
    insert into cliente_sesion (token, cliente_id) values (t, c.id);
  end if;
  return jsonb_build_object('registrado', true, 'sesion', t, 'nombre', split_part(c.nombre, ' ', 1));
end $f$;

-- Desde la app (sin clave completa) pide su link de WhatsApp para poder canjear premios
create or replace function public.cuenta_pedir_link(p_clave text)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare c clientes;
begin
  select * into c from clientes where clave = p_clave or id = cliente_de_sesion(p_clave);
  if c.id is null then raise exception 'Tu sesión venció. Entra otra vez con tu número.' using errcode = '28000'; end if;
  return pedir_acceso(c.whatsapp);
end $f$;

-- Las funciones de la cuenta (menos canjear premios) aceptan también la sesión por número
do $do$
declare f record; def text; n int := 0;
begin
  for f in
    select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace
    where s.nspname = 'public'
      and p.proname in ('mi_cuenta', 'cuenta_qr', 'cuenta_tarjeta', 'cuenta_registrar_ticket', 'cuenta_crear_pedido', 'cuenta_cancelar_pedido')
  loop
    def := pg_get_functiondef(f.oid);
    if position('cliente_de_sesion(p_clave)' in def) = 0 then
      if position('from clientes where clave = p_clave' in def) = 0 then
        raise exception 'No encontré cómo busca al cliente la función %', f.oid::regprocedure;
      end if;
      def := replace(def, 'from clientes where clave = p_clave', 'from clientes where (clave = p_clave or id = cliente_de_sesion(p_clave))');
      execute def;
      n := n + 1;
    end if;
  end loop;
  raise notice 'funciones actualizadas: %', n;
end $do$;

revoke all on function public.entrar_con_numero(text) from public;
revoke all on function public.cuenta_pedir_link(text) from public;
grant execute on function public.entrar_con_numero(text) to anon, authenticated;
grant execute on function public.cuenta_pedir_link(text) to anon, authenticated;

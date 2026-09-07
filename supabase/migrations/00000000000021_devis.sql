-- Module Devis
--
-- Entité distincte de `commande` : un devis a sa propre numérotation
-- (D2026-001), une date de validité, un cycle de vie propre, et se convertit
-- en commande quand le client accepte.
--
-- Le devis reste consultable après conversion : `devis.commande_id` garde le
-- lien vers la commande créée.

create type statut_devis as enum ('brouillon', 'envoye', 'accepte', 'refuse', 'expire');

create table public.devis (
  id uuid primary key default gen_random_uuid(),
  -- Attribué automatiquement au passage en « envoyé » : on ne veut pas de
  -- trous dans la numérotation à cause de brouillons supprimés.
  numero text unique,
  client_id uuid references public.client(id) on delete set null,
  statut statut_devis not null default 'brouillon',

  date_devis date not null default current_date,
  date_validite date not null default (current_date + 30),

  type_evenement text,
  date_evenement date,
  notes text,

  -- Mêmes notions que sur commande, pour que la conversion soit un simple report.
  remise numeric(10,2),
  mode_remise text not null default 'retrait'
    check (mode_remise in ('retrait', 'livraison')),
  zone_livraison_id uuid references public.zone_livraison(id) on delete set null,
  frais_livraison numeric(10,2) not null default 0 check (frais_livraison >= 0),
  adresse_livraison text,
  latitude  numeric(10,7),
  longitude numeric(10,7),

  total numeric(10,2) not null default 0,

  -- Renseigné à l'acceptation : trace la commande issue de ce devis.
  commande_id uuid references public.commande(id) on delete set null,

  envoye_at  timestamptz,
  accepte_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),

  check (date_validite >= date_devis)
);

create table public.devis_ligne (
  id uuid primary key default gen_random_uuid(),
  devis_id uuid not null references public.devis(id) on delete cascade,
  produit_id uuid references public.produit(id) on delete set null,
  quantite int not null default 1 check (quantite > 0),
  prix_unitaire numeric(10,2) not null default 0,
  declinaison text
);

create index devis_statut_idx      on public.devis(statut);
create index devis_client_idx      on public.devis(client_id);
create index devis_ligne_devis_idx on public.devis_ligne(devis_id);

-- ---------------------------------------------------------------------------
-- Numérotation D2026-001 — même mécanisme que fn_attribuer_numero_facture.
-- ---------------------------------------------------------------------------
create or replace function public.fn_attribuer_numero_devis()
returns trigger
language plpgsql as $$
declare
  annee int;
  prochain int;
begin
  if new.statut <> 'brouillon' and new.numero is null then
    annee := extract(year from coalesce(new.date_devis, current_date))::int;
    -- Verrou conseil pour éviter deux numéros identiques en cas de créations
    -- concurrentes. Forme à deux arguments : espace de verrous distinct de
    -- celui des factures, qui utilise la forme à un argument.
    perform pg_advisory_xact_lock(annee, 7);
    select coalesce(max(cast(substring(numero from '\d+$') as int)), 0) + 1
      into prochain
      from public.devis
     where numero like ('D' || annee || '-%');
    new.numero := 'D' || annee || '-' || lpad(prochain::text, 3, '0');
  end if;
  return new;
end;
$$;

drop trigger if exists trg_numero_devis_insert on public.devis;
create trigger trg_numero_devis_insert
before insert on public.devis
for each row execute function public.fn_attribuer_numero_devis();

-- NB : corrigé par la migration 22 — l'écoute limitée à `statut` laissait
-- l'app effacer un numéro déjà attribué en renvoyant la ligne entière.
drop trigger if exists trg_numero_devis_update on public.devis;
create trigger trg_numero_devis_update
before update of statut on public.devis
for each row execute function public.fn_attribuer_numero_devis();

-- ---------------------------------------------------------------------------
-- Conversion devis → commande.
-- Fait en SQL pour être atomique : soit la commande et toutes ses lignes
-- existent, soit rien. Renvoie l'id de la commande créée.
-- ---------------------------------------------------------------------------
create or replace function public.fn_convertir_devis_en_commande(p_devis_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public as $$
declare
  d public.devis%rowtype;
  v_commande_id uuid;
  v_pourcent numeric;
  v_acompte numeric;
begin
  select * into d from public.devis where id = p_devis_id for update;
  if not found then
    raise exception 'devis_introuvable';
  end if;
  if d.commande_id is not null then
    -- Déjà converti : on renvoie la commande existante plutôt que d'en créer
    -- une seconde.
    return d.commande_id;
  end if;

  select coalesce(valeur::numeric, 30) into v_pourcent
    from public.config where cle = 'acompte_pourcent';
  v_pourcent := coalesce(v_pourcent, 30);
  v_acompte := round(d.total * v_pourcent / 100, 2);

  insert into public.commande (
    client_id, canal, type_evenement, date_evenement, statut,
    total, acompte, notes, remise,
    mode_remise, zone_livraison_id, frais_livraison,
    adresse_livraison, latitude, longitude
  ) values (
    d.client_id, 'manuel', d.type_evenement, d.date_evenement, 'brouillon',
    d.total, v_acompte, d.notes, d.remise,
    d.mode_remise, d.zone_livraison_id, d.frais_livraison,
    d.adresse_livraison, d.latitude, d.longitude
  ) returning id into v_commande_id;

  insert into public.commande_ligne (commande_id, produit_id, quantite, prix_unitaire, declinaison)
  select v_commande_id, l.produit_id, l.quantite, l.prix_unitaire, l.declinaison
    from public.devis_ligne l
   where l.devis_id = p_devis_id;

  update public.devis
     set commande_id = v_commande_id,
         statut = 'accepte',
         accepte_at = coalesce(accepte_at, now()),
         updated_at = now()
   where id = p_devis_id;

  return v_commande_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Expiration automatique : un devis envoyé dont la validité est dépassée
-- passe en « expiré ». Balayage quotidien à 6h heure Réunion (2h UTC).
-- ---------------------------------------------------------------------------
create or replace function public.fn_expirer_devis()
returns void
language sql
security definer
set search_path = public as $$
  update public.devis
     set statut = 'expire', updated_at = now()
   where statut = 'envoye'
     and date_validite < current_date;
$$;

select cron.schedule(
  'expirer-devis-quotidien',
  '0 2 * * *',
  $$select public.fn_expirer_devis();$$
);

-- ---------------------------------------------------------------------------
-- RLS : mêmes conventions que le reste du schéma (accès complet aux
-- utilisateurs authentifiés, rien pour anon — un devis n'est pas public).
-- ---------------------------------------------------------------------------
alter table public.devis       enable row level security;
alter table public.devis_ligne enable row level security;

create policy "auth_crud_devis" on public.devis
  for all to authenticated using (true) with check (true);
create policy "auth_crud_devis_ligne" on public.devis_ligne
  for all to authenticated using (true) with check (true);

comment on table  public.devis is 'Devis clients, convertibles en commande à l''acceptation';
comment on column public.devis.numero is 'Format D2026-001, attribué au passage en « envoyé »';
comment on column public.devis.commande_id is 'Commande créée à l''acceptation — garde la traçabilité devis → commande';

-- Correctif : protéger le numéro de devis contre l'effacement.
--
-- La version initiale déclarait le trigger `before update of statut`, en
-- reprenant la logique des factures. Mais l'app Swift renvoie la LIGNE
-- ENTIÈRE à chaque sauvegarde (encodage synthétisé, pas d'encode(to:)
-- custom). Un écran ouvert avant l'envoi — ou un devis envoyé depuis un
-- autre appareil pendant qu'on l'édite ici — porte encore numero = NULL :
-- l'enregistrement effaçait alors le numéro, sans que le trigger ne se
-- redéclenche puisque le statut n'avait pas changé.
--
-- Deux changements :
--   1. le trigger écoute désormais TOUTES les colonnes en UPDATE ;
--   2. la fonction restaure explicitement l'ancien numéro plutôt que de
--      s'appuyer sur le fait que la valeur envoyée serait correcte.

create or replace function public.fn_attribuer_numero_devis()
returns trigger
language plpgsql as $$
declare
  annee int;
  prochain int;
begin
  -- Un numéro déjà attribué ne s'efface jamais : il est écrit sur le PDF
  -- envoyé au client et sert de référence commerciale.
  if tg_op = 'UPDATE' and new.numero is null and old.numero is not null then
    new.numero := old.numero;
  end if;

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

-- Réécoute toutes les colonnes, plus seulement `statut`.
drop trigger if exists trg_numero_devis_update on public.devis;
create trigger trg_numero_devis_update
before update on public.devis
for each row execute function public.fn_attribuer_numero_devis();

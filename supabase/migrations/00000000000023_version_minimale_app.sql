-- Garde-fou de mise à jour : version minimale de l'app exigée par la base.
-- Si l'app installée est plus ancienne que ces valeurs, elle affiche un écran
-- « Mise à jour requise » (à utiliser quand une migration rend les anciennes
-- versions incompatibles). Valeur initiale 1.0.0 = personne n'est bloqué.
--
-- Les clés sont lisibles AVANT connexion (rôle anon) pour que l'écran de
-- blocage s'affiche même si l'ancienne version ne peut plus se connecter.
-- Aucune donnée sensible : ce sont deux numéros de version.

insert into config (cle, valeur) values
  ('version_min_ios',   '1.0.0'),
  ('version_min_macos', '1.0.0')
on conflict (cle) do nothing;

-- Même liste que la migration 00000000000008, plus les deux nouvelles clés.
drop policy if exists anon_config on config;
create policy anon_config on config
  for select to anon
  using (cle in (
    'acompte_pourcent', 'delai_mini_jours', 'nom_atelier',
    'adresse_atelier',  'siret_atelier',    'email_atelier', 'telephone_atelier',
    'version_min_ios',  'version_min_macos'
  ));

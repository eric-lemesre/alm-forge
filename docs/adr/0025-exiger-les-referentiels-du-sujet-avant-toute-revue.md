# ADR-0025 — Exiger les référentiels du sujet avant toute revue de code

**Statut** : Accepté
**Date** : 2027-01-02
**Décideur** : Éric Lemesre — consultation directe (voir D-2027-01-01, registre des décisions)
**Portée** : durable

## Contexte

La méthode demandait un second regard, sans dire sur quoi il s'appuie. Un
relecteur qui n'a lu ni les règles du domaine technique, ni les exigences, ni
le reste du dépôt juge selon ses préférences : il signale des choix voulus,
et réclame des contrôles qui existent ailleurs. Mesure sur un projet
instancié : 31 constats rejetés sur 38.

## Décision

- Un **référentiel** est un texte qui dit ce qu'est un bon résultat dans un
  domaine : norme, guide, règles d'équipe, liste de contrôle, compétence
  d'agent. Chaque projet déclare les siens, par sujet, dans
  `docs/revues/README.md`.
- Les pré-requis d'une revue sont les référentiels du sujet, les exigences et
  décisions du projet, et la lecture du dépôt entier (méthode, ch. 7, R11).
- La règle vaut pour tout relecteur, humain ou outillé.
- Chaque fiche consigne, par passe, les référentiels lus avec leur version, et
  l'état de la passe. Une porte le vérifie.
- Le gabarit ne nomme ni référentiel, ni outil, ni modèle, ni machine.

## Alternatives écartées

### Une règle seulement écrite

Une règle que rien ne contrôle s'oublie, surtout dans la hâte d'une fin de
lot, qui est le moment de la revue.

### Imposer une liste de référentiels

Elle vieillirait avec les techniques, et ne conviendrait ni à tous les
langages, ni à toutes les équipes. Le gabarit exige qu'il y en ait une.

### Exiger une empreinte du texte lu

Praticable pour un fichier, pas pour une norme publiée ou un livre. Une
version, une date ou une empreinte identifient toutes trois ce qui a été lu.

## Conséquences

- Ce que cela apporte : une trace de ce que le relecteur savait.
- Ce que cela coûte : une liste à tenir par projet, une section de plus par
  fiche ; les fiches anciennes se déclarent antérieures à la règle.
- Ce que cela ferme : la fiche de revue qui ne dit pas sur quoi elle repose.

## Vérification

`tools/revue-prerequis.sh`, jouée par `tools/ci.sh`, et son test d'échec
`tools/revue-prerequis-test.sh`. La porte prouve que les référentiels ont été
consignés ; seule la qualité des constats dit qu'ils ont servi.

## Références

- [Méthode, chapitre 7](../methode/07-revue-et-recette.md)
- [Exigence](../../spec/02-exigences/documentation.md#pré-requis-de-revue-consignés)

# ADR-0024 — Répercuter les corrections du gabarit par un manifeste et un outil d'alignement

**Statut** : Accepté
**Date** : 2026-12-26
**Décideur** : Éric Lemesre — consultation directe (voir D-2026-12-02, registre des décisions)
**Portée** : durable — condition de réouverture : les projets n'adaptent plus aucun fichier du gabarit, ce qui rendrait le modèle « dépendance » (ADR-0001) plus simple que des copies

## Item de conception

`dsn~repercussion-du-gabarit~1`

Chaque projet déclare dans `tools/gabarit.txt` les fichiers qu'il a repris du
gabarit, avec la version reprise. Une porte du projet, `tools/gabarit.sh`,
refuse qu'une copie déclarée identique soit modifiée sur place. Un outil du
gabarit, `tools/aligner.sh`, dit quels projets sont en retard et prépare dans
chacun une branche où les corrections sont reportées.

Covers:

- req~copies-du-gabarit-verifiees~1
- req~repercussion-outillee~1

## Contexte

ADR-0001 a choisi le dépôt-gabarit et en a nommé le coût : « la
rétro-propagation des améliorations est manuelle ». Mesure du 2026-12-26, sur
huit projets du poste de référence :

- `tools/journalisation.sh` existait en neuf copies et cinq versions ; une
  correction du gabarit n'en atteignait aucune ;
- dans les quatre projets instanciés récents, 88 à 101 fichiers sont restés
  identiques au gabarit et 12 à 15 ont été adaptés au projet ;
- dans un projet plus ancien, l'inverse : 52 fichiers adaptés, 6 identiques à
  une version du gabarit ;
- trois projets n'ont repris que quelques fichiers.

Une copie n'est donc ni toujours remplaçable, ni jamais. Rien ne disait
laquelle l'était, ni de quelle version elle venait. Les lignes de trace
(étiquettes de couverture, « Exigence servie ») diffèrent toujours : elles
citent les exigences de chaque projet.

## Décision

1. **Un manifeste par projet**, `tools/gabarit.txt` : un fichier repris par
   ligne, déclaré identique (`=`), adapté (`~`) ou non repris (`-`), les deux
   derniers avec leur raison. Un fichier du gabarit que le manifeste ne cite
   pas est donc nouveau, et proposé au projet. La
   version reprise est l'identifiant git du **contenu**, pas du commit : il
   survit à une fusion qui réécrit les commits.
2. **Une porte dans le projet**, `tools/gabarit.sh`, sans réseau et sans
   gabarit : une copie identique modifiée sur place échoue. On corrige dans
   alm-forge puis on aligne, ou on déclare l'adaptation. Les lignes de trace
   ne comptent pas.
3. **Un outil dans le gabarit**, `tools/aligner.sh` : `etat` nomme les écarts
   de chaque projet ; `preparer` ouvre une branche dans un worktree à part,
   remplace les copies identiques en gardant leurs lignes de trace, et
   fusionne à trois voies dans les copies adaptées. Un conflit n'est pas
   touché : il est nommé.
4. **L'outil s'arrête avant le commit.** Les règles de commit et la porte
   complète sont celles du projet ; la relecture et la fusion restent
   humaines.
5. **Seul le travail fusionné part** : la version répercutée est la branche
   principale du gabarit, sauf demande explicite.
6. L'instanciation dresse le manifeste du projet produit et retire l'outil
   d'alignement, propre au gabarit. Un projet antérieur s'inscrit par
   `sh tools/aligner.sh inscrire <dossier>`.

## Alternatives écartées

### Sous-module git ou `git subtree`

Le sous-module impose un dépôt de plus à chaque clone, worktree et CI, et
n'admet aucune adaptation locale. `subtree` répercute un dossier entier : il
ne distingue pas les copies adaptées des autres.

### Framework publié comme dépendance

Toujours prématuré (ADR-0001) : chaque projet instancié adapte 12 fichiers ou
plus, qu'il faudrait d'abord rendre réglables sans les modifier.

### Contrôle de retard dans la porte du projet

Le projet comparerait sa version à celle du gabarit. Il faudrait le réseau et
un accès au gabarit, et une correction de celui-ci ferait rougir tous les
projets le même jour, sans rapport avec leur travail.

### Fusion automatique dans les projets

Une nouvelle version d'une porte peut révéler de nouveaux constats. Les
traiter est un travail du projet, pas un effet de bord.

## Conséquences

- Ce que cela apporte : une correction se fait une fois ; le retard de chaque
  projet se lit en une commande ; une retouche locale oubliée ne peut plus
  être écrasée ni se perdre, puisque la porte la refuse.
- Ce que cela coûte : un manifeste de plus par projet, et une raison à écrire
  pour chaque adaptation. Le retard n'est vu que si quelqu'un lance `etat`.
- Ce que cela ferme : la correction d'une copie identique dans le seul
  projet.

## Vérification

- `tools/gabarit-test.sh` joue la porte sur chaque cas d'échec : copie
  modifiée, ligne incomplète, genre inconnu, doublon, fichier absent,
  manifeste vide.
- `tools/aligner-test.sh` joue l'outil sur un gabarit et un projet jetables :
  traces gardées, fusion, conflit et retouche laissés intacts, arbre de
  travail du projet inchangé, aucun commit créé.
- `tools/init-test.sh` vérifie que le projet produit porte un manifeste
  accepté par la porte, et plus l'outil d'alignement.

## Références

- [ADR-0001](0001-structurer-alm-forge-en-depot-gabarit.md), dont cette
  décision outille la conséquence « rétro-propagation manuelle » sans changer
  le modèle.
- Méthode, [chapitre 18 — Répercussion du gabarit](../methode/18-repercussion-du-gabarit.md).

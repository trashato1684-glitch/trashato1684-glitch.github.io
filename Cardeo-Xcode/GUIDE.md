# Cardeo + widgets — installation

Le projet est déjà configuré : l’appli, les deux widgets, le partage des données (App Group) et le même identifiant que ton appli actuelle (ton historique est repris).

## 1. Ouvrir
Décompresse le zip, puis double-clique sur **Cardeo.xcodeproj**.
Attends que Xcode ait fini de charger (barre en haut de la fenêtre).

## 2. Choisir ton compte (2 fois)
1. Dans la colonne de gauche, clique tout en haut sur **Cardeo** (icône bleue).
2. Dans la liste **TARGETS**, clique **Cardeo** → onglet **Signing & Capabilities** → **Team** : **Yann Coindreau (Personal Team)**.
3. Clique ensuite **CardeoWidgetExtension** → même onglet → même **Team**.

## 3. Installer
1. Branche ton iPhone et déverrouille-le.
2. En haut de Xcode : schéma **Cardeo**, puis choisis **ton iPhone** (sous « iOS Device », pas un simulateur).
3. Clique **▶︎**. Cardeo remplace l’ancienne version sur ton iPhone et garde tes données.

## 4. Ajouter les widgets
Sur l’écran d’accueil : appui long → **Modifier** → **Ajouter un widget** → **Cardeo** → choisis **Dayscore** (petit) ou **Carte du jour** (moyen).

---

## Si ça coince
- **Erreur rouge** (compilation ou signature) : fais une capture ou copie le texte, et envoie-le à Claude.
- **Erreur qui parle d’App Groups** avec le compte gratuit : envoie-la à Claude.
- **Le widget affiche 0** : ouvre l’appli une fois puis reviens à l’écran d’accueil.
- L’ancien dossier **Cardeo.swiftpm** ne sert plus : garde-le de côté tant que tout ne marche pas.

---

## Nouveautés (1er déc.) — à vérifier une fois dans Xcode
1. Cible **Cardeo** → **Signing & Capabilities** : la capacité **HealthKit** doit apparaître. Si ce n’est pas le cas : **+ Capability** → **HealthKit**.
2. Lance l’appli, puis Accueil → **Connecter Apple Santé** et autorise tout ce que tu veux partager.
3. Live Activity du repos : rien à régler. Si elle n’apparaît pas : Réglages iPhone → Cardeo → **Activités en direct** activées.
4. Sauvegarde : Réglages (roue dentée de l’Accueil) → **Exporter mes données** → enregistre dans iCloud Drive.

---

## Tests automatiques (2 déc.) — à installer une fois
1. Dans Xcode : **File › New › Target…** → **Unit Testing Bundle** → Suivant.
2. Product Name : **CardeoTests** · Testing System : **Swift Testing** · Target to be Tested : **Cardeo** → Finish.
3. Dans le Finder, glisse **Tests-a-ajouter/CardeoLogicTests.swift** dans le dossier **CardeoTests** créé par Xcode (et supprime le fichier d'exemple CardeoTests.swift).
4. Choisis un **simulateur** iPhone en haut de Xcode, puis **Cmd+U**. Chaque test doit afficher une coche verte.

## Tour de test sur l'iPhone
- [ ] **Séance muscu** : ouvrir une carte, Démarrer, valider des séries (le chrono de repos part), fermer avec ✕ puis rouvrir (la séance reprend), Terminer → écran de score.
- [ ] **Séance Rest** : marée qui respire, consigne sous le chrono, vibrations, liste des étapes (chevron) et « Passer à l'étape suivante », Terminer.
- [ ] **Repas du deck** : ouvrir un plat, « J'ai mangé ça », la note Repas monte sur l'Accueil.
- [ ] **Repas libre** : bouton + du Food Deck, taille Moyen, Ajouter ; le supprimer en glissant.
- [ ] **Joker** (1 ou 2 par semaine, entre 9 h et 20 h) : notification, carte cachée au milieu du deck, bandeau sur l'Accueil ; « Défi relevé » (bonus dans la note) ou « Refuser » → la carte disparaît.
- [ ] **Succès** : la fenêtre de célébration s'ouvre après la fermeture d'une page de carte ; Partager.
- [ ] **Ta semaine** : Profil › Ta semaine dernière ; toucher à droite / à gauche pour changer d'écran ; Partager.
- [ ] **Decks** : changer d'onglet et revenir → la pile se redistribue ; fermer une carte → la pile ne bouge pas.
- [ ] **Widgets** : Dayscore à jour après une séance.

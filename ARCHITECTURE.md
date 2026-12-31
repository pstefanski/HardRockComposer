# HardRock Composer Architecture

Ce document décrit les principes fondamentaux de HardRock Composer.

Il constitue la référence pour toute évolution du projet.

Les règles décrites ici sont considérées comme stables.

---

# Philosophie

HardRock Composer est un moteur de génération de projets REAPER.

Le moteur est **Data Driven**.

Les données décrivent **ce qui doit être construit**.

Le code décrit **comment le construire**.

---

# Structure du projet

```
HardRockComposer/

├── Core/
│
├── Data/
│
├── Styles/
│
├── UI/
│
├── Tests/
│
├── Main.lua
├── Config.lua
├── Version.lua
│
├── CHANGELOG.md
├── ROADMAP.md
└── ARCHITECTURE.md
```

## Core

Le dossier `Core` contient uniquement la logique métier.

Exemples :

- Builder
- Tracks
- Routing
- Colors
- Properties
- Plugins

Chaque module possède une responsabilité unique.

---

## Data

Le dossier `Data` contient uniquement des données déclaratives.

Aucune logique ne doit être présente dans ce dossier.

Exemples :

- TrackLayout (commun à tous les styles)
- ColorsPalette
- DrumKit (carte MIDI d'EZdrummer 3 : articulations et parties du kit)
- Patterns/MidiNotes (ancien nom de la carte, gardé pour les styles)

---

## Styles

Un style décrit un morceau : un dossier par style dans `Styles/`, déclaré
dans `Styles/Index.lua`.

```
Styles/HardRock/
├── SongSettings.lua    tempo, signature, swing, humanisation, seeds
├── SongStructure.lua   sections, énergie, couleurs, patterns
├── Drums.lua           grooves et fills générés, patterns de batterie écrits à la main
└── TrackLayout.lua     facultatif, remplace Data/TrackLayout.lua
```

Le style généré est choisi dans `Config.Style`. `Core/StyleLoader.lua` le
charge et le transmet au Builder ; aucun module ne fait de `require` direct
sur les données d'un style.

Les positions sont en doubles croches depuis le début de la mesure, quelle
que soit la signature : une mesure en 12/8 va de 0 à 23.

### Grooves générés

Une section joue de préférence un groove généré :

```lua
patterns = { drums = { groove = "verse" } }
```

Le groove est décrit dans `Drums.grooves` par des règles, que
`Core/DrumGroove.lua` transforme en une phrase de 1, 2 ou 4 mesures :

```lua
verse = {
    phrase = 4,
    pulse = {                                  -- cymbale de tempo
        voice = "closed_hat", every = 2, velocity = 78, accent = 98,
        open = { voice = "open_hat", positions = {14}, chance = 0.4 }
    },
    kick = { positions = {0, 8}, velocity = 112,
             options = { {10, 0.5, 96}, {6, 0.25} } },   -- { position, chance [, vélocité] }
    snare = { positions = {4, 12}, velocity = 114, rimshot = 0.3 },
    ghosts = { positions = {7, 15}, chance = 0.35, velocity = 34, max = 2 },
    extras = { { voice = "high_tom", position = 7, chance = 0.5, velocity = 92 } },
    opening = { voice = "crash", velocity = 122 }   -- première mesure de la section
}
```

La phrase suit une forme question-réponse (A, réponse, A, fin) : la réponse
change une grosse caisse facultative et peut ouvrir le charley, la fin de
phrase change une autre grosse caisse et ouvre toujours le charley. Les
tirages ne dépendent que de `drum_seed` et du nom du groove : deux sections
qui utilisent le même groove jouent la même phrase. Les voix sont les
articulations de `Data/DrumKit.lua`.

Les patterns écrits à la main restent possibles (`primary`, `variation`,
`opening`), avec le vocabulaire de `Core/PatternBuilder.lua` ; la variation
joue alors toutes les 4 mesures. Les fins et les stop-time utilisent encore
des patterns écrits à la main.

### Réglages musicaux

```lua
{
    tempo = 105,             -- en noires par minute (convention REAPER)
    beats_per_bar = 12,
    beat_unit = 8,           -- 2, 4, 8 ou 16

    swing = {                -- facultatif
        amount = 0.3,        -- 0 = droit, 1 = shuffle complet (triolet)
        subdivision = 8      -- 8 : contretemps de croche, 16 : doubles croches impaires
    },

    structure_seed = 1,      -- tirage des sections facultatives
    drum_seed = 1,           -- tirage des grooves générés

    humanization = {
        enabled = true, seed = 123, velocity = 8, timing = 8,
        -- facultatif : placement moyen de chaque partie du kit, en ticks
        -- (960 par noire) ; positif = en arrière du temps
        feel = { kick = 0, snare = 8, hats = -4, toms = 4, cymbals = 0 }
    }
}
```

Avec `feel`, l'humanisation du timing se centre sur ce placement (la
plupart des coups restent proches) et les ghost notes varient moins en
vélocité. Les parties du kit sont `kick`, `snare`, `hats`, `toms`,
`cymbals` et `percussion`.

### Sections facultatives

Une section avec `chance` (entre 0 et 1) est facultative. Elle est gardée ou
retirée par un tirage déterministe basé sur `structure_seed` : le même seed
donne toujours le même morceau, un autre seed donne une autre variante.
Au moins une section doit être obligatoire (sans `chance`).

### Arrangement d'une section

Une section peut préciser comment elle se joue :

```lua
{
    id = "pre_chorus_1",
    bars = 4,
    energy = { from = 0.65, to = 0.9 },   -- rampe : de la première à la dernière mesure
    feel = "half_time",                   -- ou "double_time"
    hits = {                              -- breaks joués par tout le groupe
        { bar = 4, positions = {0, 6}, choke = true }
    },
    ending = "ring",                      -- dernière mesure : "hit", "ring" ou "choke"
    patterns = { drums = { groove = "verse", lift = "chorus" } }
}
```

- **Rampe d'énergie** : les vélocités de la batterie et de la basse suivent
  la rampe mesure par mesure, l'automation monte en pente jusqu'à la fin de
  la section et les transitions par défaut comparent la fin de la section au
  début de la suivante (`Core/Energy.lua`). La fenêtre règle le début et
  la fin de la rampe ; deux bouts égaux donnent une énergie constante.
- **Choix de groove** : `groove` (comme `lift`) accepte une liste,
  `groove = { "intro_toms", "intro_hats", "intro_ride" }`. Le seed de
  batterie en tire un ; deux sections qui proposent la même liste jouent le
  même groove (`DrumGroove.Choose`).
- **Lift** : un second groove prend la deuxième moitié de la section, par
  exemple pour faire monter un pré-refrain.
- **Feel** : en `half_time`, le backbeat passe au milieu de la mesure et la
  grosse caisse le laisse libre ; en `double_time`, la grosse caisse joue
  chaque temps et la caisse claire entre les temps (dernier triolet en 12/8).
  Réservé aux grooves générés.
- **Breaks** (`Core/Breaks.lua`) : sur chaque coup, crash (étouffé avec
  `choke`) et grosse caisse, rien d'autre dans la mesure ; la basse joue la
  fondamentale sur les mêmes coups. Le guide d'accords affiche « (break) ».
- **Fin** : la dernière mesure joue un seul coup sur le premier temps
  (crash, grosse caisse, caisse claire et tom basse), après un court fill.
  `ring` laisse sonner le crash et la basse, `hit` les coupe vite, `choke`
  étouffe le crash. Le guide d'accords affiche « (end) ».

### Accords et basse

Une section peut déclarer sa grille :

```lua
chords = { "E5", "D5", "A5", "E5" },   -- répétée jusqu'à la fin de la section
chord_bars = 1                          -- mesures par accord (0,5 = deux par mesure)
```

Symboles acceptés : fondamentale (A à G, avec # ou b), qualité facultative
(`5`, `m`, `7`, `m7`, `maj7`, `sus4`, `dim`…) et basse facultative
(`D/F#`).

La grille sert à deux choses :

- la piste **Chords** affiche un item texte par changement d'accord ;
- la piste **Bass MIDI** reçoit une ligne de basse si le style déclare
  `bass` dans `SongSettings` :

```lua
bass = {
    mode = "kick",     -- kick : fondamentale sur chaque coup de grosse caisse
                       -- eighths : fondamentale en croches
                       -- boogie : fondamentale, quinte, sixte, quinte en shuffle
                       -- octaves : croches qui alternent fondamentale et octave
                       -- drive : croches accentuées avec la grosse caisse,
                       --         étouffées entre les coups
    velocity = 100,
    legato = 0.9,      -- longueur des notes, part de l'écart avec la suivante
    lowest_note = 40,  -- facultatif : note la plus grave du registre (E2 par défaut)
    approach = {       -- facultatif : notes de passage
        chance = 0.4,
        kinds = { "chromatic", "fifth", "scale" }   -- par défaut, les trois
    },
    fills = 0.7        -- facultatif : chance d'une course avec les fills
}
```

Une section peut choisir son propre mode : `bass = { mode = "octaves" }`.
Dans la fenêtre (onglet Drums & Bass), le choix « Style (per section) »
garde le mode de chaque section, réglable dans le panneau de la section ; un
autre mode s'applique à tout le morceau.

- **Notes de passage** : avant un changement d'accord, la dernière note de
  la mesure peut mener à la fondamentale suivante, un demi-ton, une quinte
  ou un ton à côté (tirage avec le seed de batterie).
- **Courses** : quand la batterie passe à la section suivante (ou au dernier
  coup du morceau) avec un fill d'au moins deux temps, la basse joue les
  mêmes temps en croches : la fondamentale, puis jusqu'à quatre notes qui
  montent ou descendent vers la fondamentale suivante, chromatiquement ou
  dans la gamme. Le plan de batterie marque ce fill (`segment.transition`).

La basse joue la fondamentale dans l'octave qui commence à `lowest_note`, et
ne sort jamais de `lowest_note` à `lowest_note + 24` (octaves, sixte du
boogie, notes de passage et courses compris). Le défaut E2 (40)
correspond aux instruments qui, comme EZbass, jouent la corde de mi grave une
octave au-dessus du son réel, comme en notation. Pour un instrument qui
attend la hauteur réelle, utiliser `lowest_note = 28` (E1).

En mode `kick`, la basse lit le plan de batterie de la section
(`Arrangement.DrumPlan`) : elle suit les variations et les fills.

### Décompte

`count_in = { bars = 1 }` décale le morceau d'une mesure et écrit un
décompte au side stick (un coup par temps ressenti : noire pointée en 12/8),
avec un marqueur « Count-in ».

### Transitions

Une section déclare comment elle passe à la suivante :

```lua
transition = "none"     -- le groove joue jusqu'au bout
           | "pickup"   -- relance légère sur le dernier temps
           | "fill"     -- fill de 2 temps (3 quand l'énergie monte)
           | "big"      -- fill sur toute la dernière mesure
           | "build"    -- roulement de caisse claire sur les 1 ou 2 dernières mesures
```

Quand le style déclare `Drums.fills`, `Core/DrumFill.lua` génère les
transitions. Sans `transition`, une section prend celle que donne l'énergie
de la suivante : aucune à la fin du morceau, `big` quand l'énergie monte d'au
moins 0,3, `fill` sinon. L'onglet Sections permet de choisir la transition de
chaque section (« Auto » laisse le style décider).

```lua
Drums.fills = {
    toms = { "high_tom", "mid_tom", "low_tom", "floor_tom" },   -- de l'aigu au grave
    cells = { "snare", "toms", "snare_toms", "kick_snare", "flam" },
    velocity = { from = 92, to = 124 },   -- crescendo d'un fill
    kick = 104,                           -- grosse caisse sous le fill
    pickup = 0.5,                         -- chance d'une relance après 4 mesures
    phrase = 0.7,                         -- chance d'un fill après 8 mesures
    crashes = { "crash", "crash_1" },     -- crashes d'arrivée, à tour de rôle
    crash = 122
}
```

- **Fill** : assemblé à partir de cellules d'un temps tirées avec le seed de
  batterie, la caisse claire au début et les toms à la fin, qui descendent
  jusqu'au plus grave. Les vélocités montent, la grosse caisse joue chaque
  temps et la cymbale de tempo s'arrête. En 12/8, les cellules suivent la
  grille de triolets de la noire pointée.
- **Fills de phrase** : dans un groove généré, une relance peut venir après
  4 mesures et un fill de 1 ou 2 temps après 8 mesures, suivi d'un crash.
- **Arrivée** : après une transition, la section suivante commence par un
  crash et une grosse caisse, à la place du charley ; les crashes de
  `crashes` jouent à tour de rôle.

Un fill écrit à la main (`fill = "…"`) reste prioritaire. Il remplace la fin
de la dernière mesure ; sa durée `transitionBeats` est exprimée en noires
(1,5 = une noire pointée en 12/8). Sans `Drums.fills`, une section
`transition = "big"` utilise le pattern `fill_big` du style, et le MIDI est
identique à celui des versions précédentes.

---

# Architecture générale

Le moteur suit toujours le même cycle.

```
TrackLayout
      │
      ▼
 Builder
      │
      ▼
 BuildContext
      │
      ├── Tracks
      ├── Routing
      ├── Properties
      ├── Plugins
      └── ...
```

Chaque module travaille sur le même `BuildContext`.

---

# BuildContext

Le BuildContext contient les références créées pendant la génération.

Exemple :

```lua
context = {

    groups = {},

    tracks = {},

    registry = {

        groups = {},

        tracks = {}

    }

}
```

Les listes (`groups`, `tracks`) conservent l'ordre de création.

Le registre permet un accès immédiat par identifiant.

Exemple :

```lua
context.registry.tracks.kick

context.registry.groups.drums
```

---

# Identifiants

Toute entité persistante possède un identifiant unique.

Le moteur ne dépend jamais des noms affichés.

Le champ `id` est utilisé par le code.

Le champ `name` est utilisé uniquement pour l'affichage.

Exemples :

```
kick
snare
drum_bus
bass
lead_vocal
```

---

# Structure d'une piste

Une piste possède une structure fixe.

```lua
{

    -- identité

    id = "kick",

    name = "Kick",

    type = "audio",

    role = "closemic",

    color = "drums",

    --------------------------------------------------
    -- Modules
    --------------------------------------------------

    routing = {

        output = "drum_bus"

    },

    properties = {

        volume = -6,

        pan = -0.15,

        mute = false,

        solo = false

    },

    plugins = {

    },

    record = {

    },

    metadata = {

    }

}
```

Les blocs sont optionnels.

Chaque module ne lit que son propre bloc.

---

# Structure d'un groupe

Les groupes représentent uniquement l'organisation visuelle.

```lua
{

    id = "drums",

    name = "DRUMS",

    color = "drums",

    tracks = {

        ...

    }

}
```

---

# Routing

Les dossiers REAPER servent uniquement à organiser le projet.

Ils ne représentent pas des bus audio.

Les bus sont des pistes normales.

Le routage audio est réalisé exclusivement avec des Track Sends.

Exemple :

```
▼ DRUMS

    Kick
    Snare
    OH
    Room

Drum Bus
```

Flux audio :

```
Kick
    │
    ├────────────► Drum Bus

Snare
    │
    ├────────────► Drum Bus
```

Lorsqu'une piste possède un bloc `routing` :

- un Track Send est créé ;
- le Parent Send est désactivé.

---

# Plugins

Un plugin est déclaré dans le bloc `plugins` d'une piste.

```lua
{
    id = "bass_bus_1176",

    -- Candidats essayés dans l'ordre : le premier que REAPER charge l'emporte.
    plugin = {
        "VST3: UADx 1176 Rev A Compressor",     -- hérite de `preset`
        "AU: UADx 1176 Rev A Compressor",       -- hérite de `preset`
        { plugin = "VST: ReaComp (Cockos)" }    -- preset propre (aucun ici)
    },

    preset = "HRC Bass Bus 1176",

    -- Facultatif : si aucun candidat n'est disponible, un warning remplace l'erreur.
    optional = true
}
```

Règles :

- `plugin` peut aussi être un simple nom ;
- un candidat écrit comme un nom hérite du `preset` de la déclaration ;
- un candidat écrit comme une table utilise son propre `preset` : c'est la
  forme à employer pour les plugins de remplacement REAPER ;
- un preset est cherché d'abord dans REAPER, puis dans `Presets/` (état du
  plugin exporté par `ExportPresets.lua`, appliqué seulement au même plugin
  dans le même format) ;
- un preset introuvable n'arrête pas la génération : le plugin garde ses
  réglages par défaut ;
- un plugin non optionnel introuvable arrête la génération.

Rien n'est affiché pendant le chargement. En fin de génération, la console
affiche un rapport d'une ligne par catégorie : plugins chargés, remplacés,
ignorés, presets chargés, lus dans `Presets/` ou introuvables.

---

# Automation

Une piste peut suivre l'énergie des sections :

```lua
automation = {
    volume = { low = -3, high = 0 }    -- dB à l'énergie 0 et à l'énergie 1
}
```

Le décalage s'ajoute au volume de la piste (`properties.volume`) et est écrit
dans l'enveloppe de volume, un point carré au début de chaque section.

---

# Interface

`Main.lua` ouvre la fenêtre si ReaImGui est installé, sinon il génère
directement.

```
UI/App.lua            boucle ReaImGui (defer), API ReaImGui 0.10
UI/Window.lua         état, barre principale, onglets, progression, résultat
UI/SongTab.lua        tempo (tap), tonalité, seeds, décompte, destination
UI/StructureTab.lua   frise, bibliothèque, panneau de la section
UI/DrumsTab.lua       swing, humanisation, ligne de basse, récapitulatif
UI/PluginsTab.lua     état estimé des plugins
UI/Widgets.lua        potentiomètres, sélecteurs, tuiles, pastilles, grille de pas
UI/Icons.lua          icônes dessinées (aucune police d'icônes)
UI/Theme.lua          couleurs et arrondis du thème « studio »
UI/Labels.lua         libellés des valeurs de la session
      │
      ├── Session        choix de l'utilisateur, appliqués à une copie du style
      ├── Generator      génération et mise à jour du MIDI seul (aussi utilisée sans fenêtre)
      └── PluginScanner  état estimé des plugins installés
```

Les onglets sont des boutons à icône dessinés par la fenêtre (et non la
barre d'onglets d'ImGui), pour garder sur la même ligne le résumé du
morceau ; seul l'onglet choisi est dessiné. Les icônes sont tracées dans une
grille de 16 × 16 avec la liste de dessin d'ImGui. Les sélecteurs ont trois
formes : bandeau sombre au choix souligné d'ambre, touches (tonalité) et
tuiles (ligne de basse).

La fenêtre ne contient aucune logique métier : tout passe par `Session`,
`Generator` et `PluginScanner`, testés sans REAPER. Chaque fonction de
dessin reçoit le module ImGui en paramètre. Les tests font tourner la
fenêtre avec un faux ReaImGui (`Tests/FakeImGui.lua`) qui n'expose que les
fonctions utilisées, vérifie que chaque `Push` a son `Pop`, et simule les
clics, les potentiomètres et le glisser-déposer.

## Frise de l'onglet Structure

Chaque section est un bloc aussi large que ses mesures (au moins 46 px),
de la couleur de sa région (`Data/ColorsPalette.lua`), le texte sombre sur
les couleurs claires. Une section jouée selon le seed est hachurée, une
section désactivée presque transparente, la section choisie entourée de
blanc. L'énergie est dessinée sous la frise, en pente pour une rampe, avec
un losange pour des coups d'ensemble et un carré pour une fin.

- Glisser un bloc sur un autre le place avant ou après lui, selon la
  moitié survolée (`Session.MoveSectionTo`).
- Glisser une section de la bibliothèque l'ajoute avec ses valeurs par
  défaut (`Session.InsertSection`) ; un clic l'ajoute après la section
  choisie.
- Tirer le bord droit d'un bloc change ses mesures (de 1 à 256). L'échelle
  en pixels par mesure est prise au début du geste, pour que la frise ne
  bouge pas sous la souris pendant que les blocs se redimensionnent.
- La corbeille en haut à droite d'un bloc supprime la section
  (`Session.RemoveSection`). Elle n'apparaît pas s'il ne reste qu'une
  section.

## Choix d'une section

```lua
{
    source = "bridge", name = "Bridge", bars = 8,
    energy = 0.7, energy_end = 0.7,  -- une rampe quand ils diffèrent
    play = "seed",                    -- always, never, seed
    transition = "auto",              -- auto ou un type de Transitions
    feel = "half_time",               -- normal, half_time, double_time
    groove = "auto",                  -- auto ou un groove du style
    bass = "style",                   -- style ou un mode de basse
    hits = { positions = {0, 6, 12}, choke = true }, -- dernière mesure
    ending = "none"                   -- none, hit, ring, choke
}
```

Le feel et le groove ne s'appliquent qu'aux sections dont la batterie est
générée (`patterns.drums.groove`). Les coups d'ensemble de la fenêtre sont
ceux de la dernière mesure : ils suivent la longueur de la section, et ceux
du style sur d'autres mesures restent tant que la section est assez longue.

Pour le morceau, `humanize` multiplie les variations de l'humanisation du
style (0 : jeu droit), `approach` et `runs` règlent les chances des notes
de passage et des courses de basse. Les valeurs par défaut redonnent le
style tel quel : le MIDI des styles ne change pas.

## Progression et fermeture

`Generator.Start` renvoie une tâche : chaque `Step()` reprend une coroutine
qui exécute une étape du Builder (`Builder.Stages`), puis rend la main à la
fenêtre, qui affiche la barre de progression et la liste des étapes. Le
bloc d'annulation reste ouvert de la première à la dernière étape : une
seule entrée d'annulation. `Generator.Run` exécute toutes les étapes d'un
coup (génération sans fenêtre).

Pendant la génération, les boutons sont désactivés et la fenêtre n'a pas de
bouton de fermeture. Elle se ferme après un succès ; elle reste ouverte
pour afficher une erreur ou les avertissements d'une mise à jour.

Les choix sont enregistrés par style dans l'ExtState de REAPER
(`HardRockComposer/session.<Style>`), avec le dernier style utilisé. Un
choix inconnu ou invalide revient à la valeur du style
(`Session.Normalize`).

La tonalité du style est déclarée dans `SongSettings.key` ; choisir une
autre tonalité transpose tous les accords (basse et piste Chords).

---

# Wrapper REAPER

Aucun module ne doit appeler directement l'API REAPER.

Toutes les interactions passent par :

```
Core/Reaper.lua
```

Cette règle permet :

- d'isoler l'API REAPER ;
- de simplifier les tests ;
- de limiter les dépendances.

---

# Responsabilités des modules

Chaque module possède une responsabilité unique.

| Module | Responsabilité |
|---------|----------------|
| Builder | Orchestration |
| Validator | Validation des données avant génération |
| Project | Réinitialisation, tempo et signature |
| StyleLoader | Chargement d'un style |
| Song | Disposition des sections, sections facultatives |
| Timing | Conversions mesures / noires, swing |
| PatternBuilder | Vocabulaire de description des patterns |
| DrumGroove | Génération des grooves de batterie à partir des règles d'un style |
| DrumFill | Fills, roulements et crashes d'arrivée générés |
| Transitions | Choix de la transition d'une section |
| Random | Générateur pseudo-aléatoire déterministe |
| Arrangement | Batterie MIDI, plan de batterie, décompte |
| Harmony | Symboles d'accords, grille d'une section |
| Bass | Ligne de basse MIDI |
| ChordGuide | Piste de grille d'accords |
| Automation | Enveloppes pilotées par l'énergie |
| Energy | Énergie d'une section, rampes |
| Breaks | Coups d'ensemble et fins de morceau |
| PresetStore | Lecture et écriture des états de plugins dans `Presets/` |
| PresetExport | Export des presets HRC chargés |
| Session | Choix de l'utilisateur, application au style, sauvegarde |
| Serialize | Lecture et écriture de données Lua sans code |
| Generator | Génération à partir d'un style et des choix |
| PluginScanner | État estimé des plugins installés |
| UI/Window | Fenêtre ReaImGui : état, barre principale, progression |
| UI/SongTab, StructureTab, DrumsTab, PluginsTab | Onglets de la fenêtre |
| UI/Widgets, Theme, Labels | Contrôles dessinés, thème, libellés |
| Tracks | Création des pistes |
| Colors | Couleurs |
| Routing | Routage audio |
| Properties | Propriétés natives |
| Plugins | Insertion des plugins, remplacements et rapport |
| Logger | Journalisation |
| Reaper | Wrapper API |

---

# Ordre de construction

Le Builder exécute toujours les modules dans un ordre déterministe.

```
Validation des données

↓

Project (reset, marqueurs, tempo, signature)

↓

Tracks → Routing → Properties → Plugins

↓

Song → Markers → Regions

↓

Patterns, grooves et fills → Arrangement (batterie, décompte)

↓

Bass → ChordGuide → Automation
```

Chaque étape peut utiliser les résultats des étapes précédentes.

La validation s'exécute avant toute modification du projet : si les données
sont invalides, toutes les erreurs sont listées et le projet courant reste
intact.

L'étape `Project` s'exécute en premier, car toute conversion
mesure → temps dépend de la carte de tempo.

## Mise à jour du MIDI seul

`Builder.Build(style, "update_midi")` (bouton « Update MIDI only ») réécrit
le morceau d'un projet déjà généré sans recréer ses pistes :

```
Validation des données

↓

Locate (pistes retrouvées par leur marque, aucune modification)

↓

Tempo → Clear (items marqués, marqueurs et régions enregistrés,
               enveloppes de volume pilotées par l'énergie)

↓

Song → Markers → Regions → Patterns → Arrangement → Bass → ChordGuide → Automation
```

Les étapes Project, Tracks, Routing, Properties et Plugins ne s'exécutent
pas : les pistes, leurs réglages, les plugins, le routage et les prises
audio restent intacts. Aucun onglet de projet n'est ouvert.

Tout ce que le script crée est marqué (`Core/Marks.lua`) :

| Objet | Marque |
|-------|--------|
| Piste | `P_EXT:HRC_ID` = id de la piste dans le layout |
| Dossier | `P_EXT:HRC_ID` = `group:<id>` |
| Item MIDI ou texte | `P_EXT:HRC_ID` = `generated` |
| Marqueurs et régions | leurs index, dans l'état du projet (`HardRockComposer` / `markers`) |

`Update.Locate` s'arrête avant toute modification s'il manque une piste
MIDI ou de guide (EZD MIDI, Bass MIDI, Chords). Une piste automatisée
absente est signalée et son automation ignorée.

Un projet généré avant les marques est reconnu au nom de ses pistes (seule
exception à la règle « pas de recherche par nom », limitée aux noms uniques
du layout), avec un avertissement : ses items MIDI et texte des pistes MIDI
et de guide, et tous ses marqueurs et régions, sont remplacés, puis ses
pistes sont marquées.

---

# Tests

Les tests s'exécutent hors de REAPER, avec un interpréteur Lua 5.4+ :

```
lua Tests/run.lua
```

`Tests/MockReaper.lua` remplace l'API `reaper` par un état en mémoire.
C'est possible parce qu'aucun module n'appelle l'API directement :
tout passe par `Core/Reaper.lua`.

Toute nouvelle fonctionnalité doit être accompagnée de tests.

---

# Principes de développement

Toute nouvelle fonctionnalité doit respecter les règles suivantes.

## Une responsabilité par module

Un module ne fait qu'une seule chose.

---

## Une fonctionnalité par commit

Chaque commit doit :

- être compilable ;
- être testable ;
- ne pas casser les fonctionnalités existantes.

---

## Pas de recherche par nom

Le moteur utilise exclusivement les identifiants (`id`).

Exemple :

```lua
context.registry.tracks.kick
```

Jamais :

```lua
FindTrackByName("Kick")
```

---

## Data First

Le moteur ne contient jamais de valeurs métier codées en dur.

Toutes les informations proviennent des fichiers présents dans `Data/` et `Styles/`.

---

# Vision

L'objectif est de construire un moteur :

- modulaire ;
- déterministe ;
- maintenable ;
- extensible ;
- indépendant des noms affichés.

La même configuration doit toujours produire exactement le même projet REAPER.
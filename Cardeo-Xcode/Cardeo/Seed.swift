import Foundation
import SwiftData

/// Contenu de départ, inséré au tout premier lancement. Tout reste modifiable dans l'appli.
enum Seed {
    struct ExSeed {
        let name: String
        let sets: Int
        let reps: String
        let rest: Int
        var group: String? = nil
        /// Charge de départ (kg), 0 = à renseigner.
        var kg: Double = 0
    }

    struct CardSeed {
        let key, name, subtitle: String
        let isRest: Bool
        let a, b, c: String
        let minutes: Int
        let goal: String
        var steps: String = ""
        var exercises: [ExSeed] = []
    }

    static let cards: [CardSeed] = [
        // Programme « PPL Hybride » (page Notion « Corps ») : chaque carte = 3 supersets de 2 exercices.
        CardSeed(key: "push", name: "Push", subtitle: "Pecs · Épaules · Triceps", isRest: false,
                 a: "E6162B", b: "FF7A45", c: "7A0A24", minutes: 50, goal: "+2,5 kg au développé incliné",
                 exercises: [
                    ExSeed(name: "Développé incliné haltères", sets: 4, reps: "8–10", rest: 120, group: "push-ss1", kg: 42.5),
                    ExSeed(name: "Extension triceps à la corde", sets: 4, reps: "10–12", rest: 120, group: "push-ss1", kg: 23.75),
                    ExSeed(name: "Développé militaire haltères", sets: 3, reps: "8–10", rest: 90, group: "push-ss2", kg: 22.5),
                    ExSeed(name: "Extension unilatérale à la poulie", sets: 3, reps: "12–15", rest: 90, group: "push-ss2", kg: 7.5),
                    ExSeed(name: "Élévations latérales assis", sets: 3, reps: "10", rest: 75, group: "push-ss3", kg: 10),
                    ExSeed(name: "Écarté à la poulie", sets: 3, reps: "12–15", rest: 75, group: "push-ss3", kg: 18.75)
                 ]),
        CardSeed(key: "pull", name: "Pull", subtitle: "Dos · Biceps", isRest: false,
                 a: "1E2BFF", b: "4FA8FF", c: "0B0F6B", minutes: 50, goal: "+1 répétition aux tractions lestées",
                 exercises: [
                    ExSeed(name: "Tractions lestées", sets: 3, reps: "6–8", rest: 120, group: "pull-ss1", kg: 25),
                    ExSeed(name: "Rowing machine convergente", sets: 3, reps: "10–12", rest: 120, group: "pull-ss1", kg: 110),
                    ExSeed(name: "Reverse pec deck", sets: 3, reps: "15", rest: 90, group: "pull-ss2", kg: 5),
                    ExSeed(name: "Curl marteau poulie", sets: 4, reps: "10–12", rest: 90, group: "pull-ss2", kg: 21),
                    ExSeed(name: "Face pull", sets: 3, reps: "15", rest: 75, group: "pull-ss3", kg: 23),
                    ExSeed(name: "Curl incliné haltères", sets: 4, reps: "8–10", rest: 75, group: "pull-ss3", kg: 12.5)
                 ]),
        CardSeed(key: "legs", name: "Legs", subtitle: "Quadris · Ischios · Fessiers · Mollets", isRest: false,
                 a: "FF7A00", b: "FFC21A", c: "B83A00", minutes: 60, goal: "+5 kg au hack squat",
                 exercises: [
                    ExSeed(name: "Hack squat", sets: 4, reps: "8–10", rest: 150, group: "legs-ss1", kg: 130),
                    ExSeed(name: "Leg extension", sets: 4, reps: "15", rest: 150, group: "legs-ss1", kg: 33),
                    ExSeed(name: "Hip thrust", sets: 4, reps: "10", rest: 120, group: "legs-ss2", kg: 100),
                    ExSeed(name: "Leg curl", sets: 4, reps: "12–15", rest: 120, group: "legs-ss2", kg: 40),
                    ExSeed(name: "Fentes marchées", sets: 3, reps: "24 pas", rest: 90, group: "legs-ss3", kg: 15),
                    ExSeed(name: "Mollets à la presse", sets: 3, reps: "20", rest: 90, group: "legs-ss3", kg: 80)
                 ]),
        CardSeed(key: "upper", name: "Upper", subtitle: "Pecs · Dos · Épaules · Bras", isRest: false,
                 a: "7B2CFF", b: "C08CFF", c: "33107A", minutes: 50, goal: "+2,5 kg au développé couché",
                 exercises: [
                    ExSeed(name: "Développé couché", sets: 3, reps: "6–8", rest: 150, group: "upper-ss1", kg: 100),
                    ExSeed(name: "Rowing poitrine appuyé", sets: 3, reps: "8–12", rest: 150, group: "upper-ss1", kg: 22),
                    ExSeed(name: "Tirage vertical prise neutre", sets: 3, reps: "8–12", rest: 75, group: "upper-ss2", kg: 60),
                    ExSeed(name: "Élévations latérales poulie ou haltères", sets: 3, reps: "12–20", rest: 75, group: "upper-ss2", kg: 40),
                    ExSeed(name: "Curl poulie", sets: 3, reps: "10–15", rest: 75, group: "upper-ss3", kg: 17.5),
                    ExSeed(name: "Extension triceps corde", sets: 3, reps: "10–15", rest: 75, group: "upper-ss3", kg: 20)
                 ]),
        CardSeed(key: "lower", name: "Lower", subtitle: "Ischios · Fessiers · Mollets · Abdos", isRest: false,
                 a: "E81E8C", b: "FF7AC6", c: "7A0A4F", minutes: 50, goal: "+5 kg au soulevé de terre roumain",
                 exercises: [
                    ExSeed(name: "Soulevé de terre roumain", sets: 4, reps: "6–8", rest: 150, group: "lower-ss1", kg: 90),
                    ExSeed(name: "Relevé de jambes suspendu", sets: 4, reps: "12", rest: 150, group: "lower-ss1"),
                    ExSeed(name: "Fentes bulgares haltères", sets: 3, reps: "8–10", rest: 90, group: "lower-ss2", kg: 20),
                    ExSeed(name: "Leg curl assis", sets: 3, reps: "10–12", rest: 90, group: "lower-ss2", kg: 45),
                    ExSeed(name: "Abduction machine", sets: 3, reps: "15–20", rest: 60, group: "lower-ss3", kg: 50),
                    ExSeed(name: "Mollets assis", sets: 3, reps: "15–20", rest: 60, group: "lower-ss3", kg: 40)
                 ]),
        CardSeed(key: "rest1", name: "Mind", subtitle: "Méditation · 10 min", isRest: true,
                 a: "0FB5D6", b: "8DF0FF", c: "0B3E73", minutes: 10, goal: "Expiration de 8 s",
                 steps: Seed.mind10),
        CardSeed(key: "rest2", name: "Mind", subtitle: "Méditation · 15 min", isRest: true,
                 a: "6D5DFF", b: "E2D9FF", c: "1B1466", minutes: 15, goal: "15 min sans pause",
                 steps: Seed.mind15)
    ]

    static func makeMeals() -> [Meal] { [
        Meal(key: "oats", name: "Porridge protéiné", detail: "Avoine, whey, banane, beurre de cacahuète",
             kcal: 540, protein: 38, carbs: 62, fat: 14, hexA: "FF7A00", hexB: "FFD43B", hexC: "FF3B1F",
             position: 0, minutes: 10,
             ingredients: "Flocons d’avoine|60 g\nWhey vanille|30 g\nLait|250 ml\nBanane|1\nBeurre de cacahuète|1 c. à soupe",
             steps: "Cuire l’avoine|Fais chauffer l’avoine dans le lait 4 à 5 min en remuant.\nAjouter la whey|Hors du feu, incorpore la whey pour garder une texture lisse.\nGarnir|Banane en rondelles et beurre de cacahuète par-dessus."),
        Meal(key: "bowl", name: "Bowl poulet riz", detail: "Poulet, riz basmati, avocat, brocoli",
             kcal: 680, protein: 52, carbs: 70, fat: 20, hexA: "19C3FF", hexB: "D9A6FF", hexC: "1E2BFF",
             position: 1, minutes: 25,
             ingredients: "Blanc de poulet|150 g\nRiz basmati (cru)|80 g\nBrocoli|120 g\nAvocat|½ (70 g)\nSauce soja salée réduite|1 c. à soupe\nHuile d’olive|1 c. à café\nCitron vert|½\nGraines de sésame|1 c. à café",
             steps: "Cuire le riz|Rince le riz puis cuis-le 10 à 12 min dans l’eau bouillante. Égoutte.\nSaisir le poulet|Coupe le poulet en lanières, sale, poivre et saisis-le 6 à 8 min dans l’huile d’olive.\nBrocoli vapeur|Cuis les fleurettes 5 min à la vapeur : elles doivent rester croquantes.\nPréparer l’avocat|Coupe le demi-avocat en tranches et arrose de citron vert.\nAssembler|Riz au fond, puis poulet, brocoli et avocat. Sauce soja, jus de citron et sésame par-dessus."),
        Meal(key: "salmon", name: "Saumon patate douce", detail: "Saumon, patate douce, haricots verts",
             kcal: 620, protein: 42, carbs: 48, fat: 26, hexA: "E81E8C", hexB: "FF7A00", hexC: "E6162B",
             position: 2, minutes: 30,
             ingredients: "Pavé de saumon|150 g\nPatate douce|200 g\nHaricots verts|150 g\nHuile d’olive|1 c. à café\nCitron|½",
             steps: "Rôtir la patate douce|Coupe-la en cubes et enfourne 20 min à 200 °C avec l’huile.\nCuire le saumon|10 min au four en même temps, côté peau en dessous.\nHaricots|Cuis-les 6 min à la vapeur, puis citronne le tout."),
        Meal(key: "pasta", name: "Pâtes bolognaise", detail: "Pâtes complètes, bœuf 5 %, tomate",
             kcal: 710, protein: 45, carbs: 85, fat: 18, hexA: "E6162B", hexB: "FFD43B", hexC: "FF3B1F",
             position: 3, minutes: 25,
             ingredients: "Pâtes complètes (crues)|90 g\nBœuf haché 5 %|150 g\nCoulis de tomate|200 g\nOignon|½\nParmesan|10 g",
             steps: "Cuire les pâtes|Dans une grande eau salée, selon le paquet.\nSauce|Fais revenir l’oignon puis le bœuf, ajoute le coulis et laisse mijoter 10 min.\nServir|Mélange avec les pâtes et ajoute le parmesan."),
        Meal(key: "omelet", name: "Omelette épinards", detail: "3 œufs, épinards, feta, pain complet",
             kcal: 450, protein: 32, carbs: 28, fat: 22, hexA: "E6162B", hexB: "D9A6FF", hexC: "FF7A00",
             position: 4, minutes: 10,
             ingredients: "Œufs|3\nÉpinards frais|60 g\nFeta|30 g\nPain complet|1 tranche",
             steps: "Épinards|Fais-les tomber 1 min à la poêle.\nOmelette|Verse les œufs battus, ajoute la feta émiettée, cuis 3 min.\nServir|Avec le pain complet grillé."),
        Meal(key: "shake", name: "Shake post-séance", detail: "Whey, lait, fruits rouges, avoine",
             kcal: 390, protein: 40, carbs: 42, fat: 6, hexA: "7B2CFF", hexB: "E81E8C", hexC: "1E2BFF",
             position: 5, minutes: 3,
             ingredients: "Whey|30 g\nLait|300 ml\nFruits rouges surgelés|100 g\nFlocons d’avoine|20 g",
             steps: "Mixer|Mets tout dans le blender et mixe 30 s.\nBoire|Dans l’heure qui suit la séance."),
        Meal(key: "yogurt", name: "Skyr & fruits", detail: "Skyr, myrtilles, granola, miel",
             kcal: 320, protein: 26, carbs: 40, fat: 5, hexA: "2E14D9", hexB: "19C3FF", hexC: "D9A6FF",
             position: 6, minutes: 2,
             ingredients: "Skyr nature|200 g\nMyrtilles|80 g\nGranola|20 g\nMiel|1 c. à café",
             steps: "Assembler|Skyr dans un bol, myrtilles, granola et un filet de miel.")
    ] }

    /// Nouvelle palette (v1.3) : recolore les cartes et repas d'origine encore dans leurs couleurs de départ.
    /// Une carte dont tu as changé les couleurs n'est pas touchée.
    static let recolorCards: [String: (old: String, new: [String])] = [
        "push": ("FF4E2A", ["FF3B1F", "FFD43B", "E8165A"]),
        "pull": ("2D5BFF", ["1E2BFF", "19C3FF", "7B2CFF"]),
        "legs": ("00B86B", ["E6162B", "FF7A00", "E81E8C"]),
        "upper": ("8B3DFF", ["2E14D9", "D9A6FF", "E81E8C"]),
        "lower": ("00A8C7", ["FF7A00", "19C3FF", "E6162B"]),
        "rest1": ("9C6CFF", ["7B2CFF", "D9A6FF", "1E2BFF"]),
        "rest2": ("E0559A", ["E81E8C", "FF7A00", "2E14D9"])
    ]
    static let recolorMeals: [String: (old: String, new: [String])] = [
        "oats": ("FF8A00", ["FF7A00", "FFD43B", "FF3B1F"]),
        "bowl": ("00B86B", ["19C3FF", "D9A6FF", "1E2BFF"]),
        "salmon": ("FF4E7A", ["E81E8C", "FF7A00", "E6162B"]),
        "pasta": ("FF4E2A", ["E6162B", "FFD43B", "FF3B1F"]),
        "omelet": ("9BCB2D", ["E6162B", "D9A6FF", "FF7A00"]),
        "shake": ("8B3DFF", ["7B2CFF", "E81E8C", "1E2BFF"]),
        "yogurt": ("2D5BFF", ["2E14D9", "19C3FF", "D9A6FF"])
    ]

    /// Palettes v3 : un univers par carte, chacun autour d'une couleur dominante de la DA
    /// (Push braise, Pull électrique, Legs solaire, Upper améthyste, Lower fuchsia, Mind lagon et nuit lavande).
    /// Une carte dont tu as changé les couleurs n'est pas touchée.
    static let recolorCardsV3: [String: (old: String, new: [String])] = [
        "push": ("FF3B1F", ["E6162B", "FF7A45", "7A0A24"]),
        "pull": ("1E2BFF", ["1E2BFF", "4FA8FF", "0B0F6B"]),
        "legs": ("E6162B", ["FF7A00", "FFC21A", "B83A00"]),
        "upper": ("2E14D9", ["7B2CFF", "C08CFF", "33107A"]),
        "lower": ("FF7A00", ["E81E8C", "FF7AC6", "7A0A4F"]),
        "rest1": ("7B2CFF", ["0FB5D6", "8DF0FF", "0B3E73"]),
        "rest2": ("E81E8C", ["6D5DFF", "E2D9FF", "1B1466"]),
    ]

    static func applyPaletteV3(_ ctx: ModelContext) {
        let flag = "cardeo.palette.v3"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        for card in (try? ctx.fetch(FetchDescriptor<Card>())) ?? [] {
            if let r = recolorCardsV3[card.key], card.hexA.uppercased() == r.old {
                card.hexA = r.new[0]; card.hexB = r.new[1]; card.hexC = r.new[2]
            }
        }
        try? ctx.save()
        UserDefaults.standard.set(true, forKey: flag)
    }

    static func applyPaletteV2(_ ctx: ModelContext) {
        let flag = "cardeo.palette.v2"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        for card in (try? ctx.fetch(FetchDescriptor<Card>())) ?? [] {
            if let r = recolorCards[card.key], card.hexA.uppercased() == r.old {
                card.hexA = r.new[0]; card.hexB = r.new[1]; card.hexC = r.new[2]
            }
        }
        for meal in (try? ctx.fetch(FetchDescriptor<Meal>())) ?? [] {
            if let r = recolorMeals[meal.key], meal.hexA.uppercased() == r.old {
                meal.hexA = r.new[0]; meal.hexB = r.new[1]; meal.hexC = r.new[2]
            }
        }
        try? ctx.save()
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// Cartes Mind : un seul parcours de méditation guidée (arrivée, souffle, corps, retour).
    static let mind10 = "Arrivée|90\nRespiration 4 · 7 · 8|210\nScan du corps|240\nRetour au calme|60"
    static let mind15 = "Arrivée|90\nRespiration carrée|240\nScan du corps|300\nAncrage|180\nRetour au calme|90"

    /// Les cartes Rest deviennent Mind. Leur déroulé d'origine est remplacé par le parcours guidé ;
    /// un déroulé que tu as modifié toi-même n'est pas touché.
    static func applyMindV1(_ ctx: ModelContext) {
        let flag = "cardeo.mind.v1"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        let oldSteps: [String: (old: String, new: String)] = [
            "rest1": ("S’installer, relâcher les épaules|60\nRespiration 4 · 7 · 8|180\nScan corporel|240\nIntention pour demain|120", mind10),
            "rest2": ("S’installer, relâcher les épaules|60\nRespiration carrée|240\nScan corporel|300\nVisualisation de la semaine|180\nRetour au calme|120", mind15)
        ]
        for card in (try? ctx.fetch(FetchDescriptor<Card>())) ?? [] where card.isRest {
            if card.name == "Rest" { card.name = "Mind" }
            if let r = oldSteps[card.key], card.restSteps == r.old { card.restSteps = r.new }
        }
        try? ctx.save()
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// Programme Notion « PPL Hybride » : les exercices des cartes Push, Pull, Legs et Upper sont remplacés
    /// une fois par ceux de la page Notion (charges comprises). L'historique des séances n'est pas touché.
    static func applyNotionProgramV1(_ ctx: ModelContext) {
        applyProgram(ctx, flag: "cardeo.program.notion.v1", keys: ["push", "pull", "legs", "upper"])
        applyProgram(ctx, flag: "cardeo.program.notion.lower.v1", keys: ["lower"])
    }

    private static func applyProgram(_ ctx: ModelContext, flag: String, keys: [String]) {
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        let seeds = Dictionary(cards.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for card in (try? ctx.fetch(FetchDescriptor<Card>())) ?? [] where !card.isRest {
            guard keys.contains(card.key), let seed = seeds[card.key] else { continue }
            for old in card.exercises { ctx.delete(old) }
            card.exercises.removeAll()
            card.subtitle = seed.subtitle
            card.targetMinutes = seed.minutes
            card.goal = seed.goal
            for (j, e) in seed.exercises.enumerated() {
                let ex = Exercise(name: e.name, position: j, restSeconds: e.rest, group: e.group)
                ctx.insert(ex)
                card.exercises.append(ex)
                for k in 0..<e.sets {
                    let set = PlannedSet(position: k, reps: e.reps, kg: e.kg)
                    ctx.insert(set)
                    ex.sets.append(set)
                }
            }
        }
        // Une séance en cours sur l'ancien programme ne peut pas être reprise telle quelle.
        if let draft = SessionDraft.current, keys.contains(draft.cardKey) {
            SessionDraft.clear()
        }
        try? ctx.save()
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// Photos des exercices, reprises de la page Notion « Corps » (dossier ExercisePhotos de l'appli).
    static let notionPhotos: [String: String] = [
        "Développé incliné haltères": "exo-photo-01",
        "Extension triceps à la corde": "exo-photo-02",
        "Développé militaire haltères": "exo-photo-03",
        "Extension unilatérale à la poulie": "exo-photo-04",
        "Élévations latérales assis": "exo-photo-05",
        "Écarté à la poulie": "exo-photo-06",
        "Tractions lestées": "exo-photo-07",
        "Rowing machine convergente": "exo-photo-08",
        "Reverse pec deck": "exo-photo-09",
        "Curl marteau poulie": "exo-photo-10",
        "Face pull": "exo-photo-11",
        "Curl incliné haltères": "exo-photo-12",
        "Hack squat": "exo-photo-13",
        "Leg extension": "exo-photo-14",
        "Hip thrust": "exo-photo-15",
        "Leg curl": "exo-photo-16",
        "Fentes marchées": "exo-photo-17",
        "Mollets à la presse": "exo-photo-18",
        "Développé couché": "exo-photo-19",
        "Rowing poitrine appuyé": "exo-photo-20",
        "Tirage vertical prise neutre": "exo-photo-21",
        "Élévations latérales poulie ou haltères": "exo-photo-22",
        "Curl poulie": "exo-photo-23",
        "Extension triceps corde": "exo-photo-24",
    ]

    /// Une fois : chaque exercice sans photo reçoit celle de la page Notion (même nom).
    /// Une photo que tu as déjà mise toi-même n'est jamais remplacée.
    static func applyNotionPhotosV1(_ ctx: ModelContext) {
        let flag = "cardeo.photos.notion.v1"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        let byName = Dictionary(notionPhotos.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        for exercise in (try? ctx.fetch(FetchDescriptor<Exercise>())) ?? [] where exercise.photo == nil {
            guard let file = byName[exercise.name.lowercased()],
                  let url = Bundle.main.url(forResource: file, withExtension: "jpg"),
                  let data = try? Data(contentsOf: url) else { continue }
            exercise.photo = data
        }
        try? ctx.save()
        UserDefaults.standard.set(true, forKey: flag)
    }

    static func run(_ ctx: ModelContext) {
        let count = (try? ctx.fetchCount(FetchDescriptor<Card>())) ?? 0
        guard count == 0 else {
            applyPaletteV2(ctx)
            applyPaletteV3(ctx)
            applyMindV1(ctx)
            applyNotionProgramV1(ctx)
            applyNotionPhotosV1(ctx)
            return
        }
        UserDefaults.standard.set(true, forKey: "cardeo.mind.v1")
        UserDefaults.standard.set(true, forKey: "cardeo.program.notion.v1")
        UserDefaults.standard.set(true, forKey: "cardeo.program.notion.lower.v1")
        UserDefaults.standard.set(true, forKey: "cardeo.palette.v2")
        UserDefaults.standard.set(true, forKey: "cardeo.palette.v3")

        for (i, c) in cards.enumerated() {
            let card = Card(key: c.key, name: c.name, subtitle: c.subtitle, isRest: c.isRest,
                            hexA: c.a, hexB: c.b, hexC: c.c, position: i,
                            targetMinutes: c.minutes, goal: c.goal, restSteps: c.steps)
            ctx.insert(card)
            for (j, e) in c.exercises.enumerated() {
                let ex = Exercise(name: e.name, position: j, restSeconds: e.rest, group: e.group)
                ctx.insert(ex)
                card.exercises.append(ex)
                for k in 0..<e.sets {
                    let s = PlannedSet(position: k, reps: e.reps, kg: e.kg)
                    ctx.insert(s)
                    ex.sets.append(s)
                }
            }
        }
        for m in makeMeals() { ctx.insert(m) }
        try? ctx.save()
        applyNotionPhotosV1(ctx)
    }
}

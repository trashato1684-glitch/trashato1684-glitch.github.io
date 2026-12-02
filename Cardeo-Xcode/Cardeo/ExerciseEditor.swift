import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Créer ou modifier un exercice : nom, superset, temps de pause, séries, photo.
struct ExerciseEditor: View {
    let card: Card
    let exercise: Exercise?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    struct DraftSet: Identifiable {
        let id = UUID()
        var reps: String
        var kg: String
    }

    @State private var name = ""
    @State private var restSeconds = 90
    @State private var isSuperset = false
    @State private var partners: Set<PersistentIdentifier> = []
    @State private var sets: [DraftSet] = []
    @State private var photo: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var takingPhoto = false
    @State private var loaded = false
    @State private var confirmDelete = false

    private var others: [Exercise] {
        card.sortedExercises.filter { $0.persistentModelID != exercise?.persistentModelID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nom de l’exercice", text: $name)
                        .font(.system(size: 17))
                }

                // Photo de l'exercice (machine, position…) : depuis la photothèque ou l'appareil photo.
                Section("Photo") {
                    if let photo, let image = UIImage(data: photo) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 180)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .listRowInsets(EdgeInsets())
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photo == nil ? "Choisir dans la photothèque" : "Changer la photo", systemImage: "photo.on.rectangle")
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { takingPhoto = true } label: {
                            Label("Prendre une photo", systemImage: "camera")
                        }
                    }
                    if photo != nil {
                        Button("Retirer la photo", role: .destructive) { withAnimation { self.photo = nil } }
                    }
                }

                Section {
                    Toggle("C’est un superset ?", isOn: $isSuperset.animation())
                        // L'accent global de l'app est blanc : sans cette teinte, l'interrupteur activé
                        // devient une pastille toute blanche où l'on ne voit plus le bouton.
                        .tint(Theme.positive)
                    if isSuperset {
                        ForEach(others, id: \.persistentModelID) { e in
                            let on = partners.contains(e.persistentModelID)
                            Button {
                                if on { partners.remove(e.persistentModelID) } else { partners.insert(e.persistentModelID) }
                            } label: {
                                HStack {
                                    Text(e.name).foregroundStyle(.white)
                                    Spacer()
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(on ? .white : .white.opacity(0.4))
                                }
                            }
                        }
                    }
                } footer: {
                    if isSuperset {
                        Text("Les exercices s’enchaînent sans pause. Le chrono démarre quand toutes les séries du tour sont validées.")
                    }
                }

                Section {
                    Stepper(value: $restSeconds, in: 0...600, step: 15) {
                        Text(Fmt.rest(restSeconds)).monospacedDigit()
                    }
                } header: {
                    Text(verbatim: isSuperset ? "Pause après le superset" : "Temps de pause")
                }

                Section("Séries") {
                    ForEach($sets) { $set in
                        HStack(spacing: 12) {
                            Text("\((sets.firstIndex { $0.id == set.id } ?? 0) + 1)")
                                .frame(width: 22)
                                .foregroundStyle(Theme.secondary)
                            TextField(card.categoryKind == .cardio ? "Durée / dist." : "Rép.", text: $set.reps)
                                .keyboardType(.numbersAndPunctuation)
                            TextField(card.categoryKind == .cardio ? "Charge" : "Poids (kg)", text: $set.kg)
                                .keyboardType(.decimalPad)
                        }
                        .monospacedDigit()
                    }
                    .onDelete { sets.remove(atOffsets: $0) }
                    Button {
                        let last = sets.last
                        sets.append(DraftSet(reps: last?.reps ?? "10", kg: last?.kg ?? ""))
                    } label: {
                        Label("Ajouter une série", systemImage: "plus")
                    }
                }

                if exercise != nil {
                    Section {
                        Button("Supprimer l’exercice", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackground(colors: card.palette.aurora))
            .navigationTitle(exercise == nil ? "Nouvel exercice" : "Modifier l’exercice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Supprimer cet exercice ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) { deleteExercise() }
            }
            .fullScreenCover(isPresented: $takingPhoto) {
                CameraPicker { image in
                    if let data = image.jpegData(compressionQuality: 0.9) { photo = Self.shrink(data) }
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        photo = Self.shrink(data)
                    }
                }
            }
            .onAppear(perform: load)
        }
    }

    // MARK: Chargement / enregistrement

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let e = exercise else {
            sets = [DraftSet(reps: "10", kg: ""), DraftSet(reps: "10", kg: ""), DraftSet(reps: "10", kg: "")]
            return
        }
        name = e.name
        restSeconds = e.restSeconds
        photo = e.photo
        sets = e.sortedSets.map { DraftSet(reps: $0.reps, kg: $0.kg > 0 ? Fmt.weight($0.kg) : "") }
        if let g = e.group {
            isSuperset = true
            partners = Set(card.exercises.filter { $0.group == g && $0.persistentModelID != e.persistentModelID }
                .map(\.persistentModelID))
        }
    }

    private func save() {
        let target: Exercise
        if let exercise {
            target = exercise
        } else {
            let next = (card.exercises.map(\.position).max() ?? -1) + 1
            target = Exercise(name: name, position: next, restSeconds: restSeconds)
            context.insert(target)
            card.exercises.append(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.restSeconds = restSeconds
        target.photo = photo

        let old = target.sets
        target.sets.removeAll()
        for s in old { context.delete(s) }
        for (k, d) in sets.enumerated() {
            let kg = Double(d.kg.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
            let s = PlannedSet(position: k, reps: d.reps.isEmpty ? "10" : d.reps, kg: kg)
            context.insert(s)
            target.sets.append(s)
        }

        applySuperset(to: target)
        try? context.save()
        dismiss()
    }

    private func applySuperset(to target: Exercise) {
        let oldGroup = target.group
        if isSuperset && !partners.isEmpty {
            let gid = oldGroup ?? UUID().uuidString
            for e in card.exercises where e.group == gid && e !== target && !partners.contains(e.persistentModelID) {
                e.group = nil
            }
            target.group = gid
            for e in card.exercises where partners.contains(e.persistentModelID) {
                e.group = gid
                e.restSeconds = restSeconds
            }
            // Les membres du superset se suivent dans le programme.
            var ordered = card.sortedExercises
            let firstIndex = ordered.firstIndex { $0.group == gid } ?? 0
            let members = ordered.filter { $0.group == gid }
            ordered.removeAll { $0.group == gid }
            ordered.insert(contentsOf: members, at: min(firstIndex, ordered.count))
            for (i, e) in ordered.enumerated() { e.position = i }
        } else {
            target.group = nil
        }
        // Un superset d'un seul exercice n'en est plus un.
        var counts: [String: Int] = [:]
        for e in card.exercises { if let g = e.group { counts[g, default: 0] += 1 } }
        for e in card.exercises { if let g = e.group, (counts[g] ?? 0) < 2 { e.group = nil } }
    }

    private func deleteExercise() {
        guard let exercise else { return }
        card.exercises.removeAll { $0 === exercise }
        context.delete(exercise)
        for (i, e) in card.sortedExercises.enumerated() { e.position = i }
        var counts: [String: Int] = [:]
        for e in card.exercises { if let g = e.group { counts[g, default: 0] += 1 } }
        for e in card.exercises { if let g = e.group, (counts[g] ?? 0) < 2 { e.group = nil } }
        try? context.save()
        dismiss()
    }

    static func shrink(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let thumb = image.preparingThumbnail(of: CGSize(width: 900, height: 900 * image.size.height / max(1, image.size.width))) ?? image
        return thumb.jpegData(compressionQuality: 0.8)
    }
}

import SwiftUI
import PhotosUI

let categories = ["Hauts", "Bas", "Vestes", "Chaussures", "Accessoires"]
let saisons = ["Toute l'année", "Été", "Hiver", "Mi-saison"]

struct Vetement: Identifiable, Codable {
    var id = UUID()
    var nom = "", marque = "", couleur = ""
    var categorie = "Hauts", saison = "Toute l'année"
    var favori = false
    var photo: String?
}
struct Tenue: Identifiable, Codable {
    var id = UUID()
    var nom = ""
    var pieces: [UUID] = []
    var portee = 0
}
struct Base: Codable {
    var vetements: [Vetement] = []
    var tenues: [Tenue] = []
}

let dossier = URL.documentsDirectory

@Observable final class Store {
    private let url = dossier.appending(path: "dressing.json")
    var base = Base() {
        didSet { try? JSONEncoder().encode(base).write(to: url, options: .atomic) }
    }
    init() {
        if let d = try? Data(contentsOf: url), let b = try? JSONDecoder().decode(Base.self, from: d) { base = b }
    }
    func garder(_ v: Vetement) {
        if let i = base.vetements.firstIndex(where: { $0.id == v.id }) { base.vetements[i] = v }
        else { base.vetements.insert(v, at: 0) }
    }
    func garder(_ t: Tenue) {
        if let i = base.tenues.firstIndex(where: { $0.id == t.id }) { base.tenues[i] = t }
        else { base.tenues.insert(t, at: 0) }
    }
    func pieces(_ t: Tenue) -> [Vetement] {
        t.pieces.compactMap { id in base.vetements.first { $0.id == id } }
    }
}

@main struct DressingApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Vêtements", systemImage: "tshirt.fill") { VetementsView() }
                Tab("Tenues", systemImage: "square.stack.fill") { TenuesView() }
                Tab("Aujourd'hui", systemImage: "sparkles") { JourView() }
            }
            .tint(.purple)
            .tabBarMinimizeBehavior(.onScrollDown)
            .environment(store)
        }
    }
}

struct Vignette: View {
    let v: Vetement
    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let n = v.photo, let img = UIImage(contentsOfFile: dossier.appending(path: n).path) {
                    Image(uiImage: img).resizable().scaledToFit()
                } else {
                    Image(systemName: "tshirt").font(.largeTitle).foregroundStyle(.secondary)
                }
            }
            .clipShape(.rect(cornerRadius: 22))
    }
}

let grille = [GridItem(.adaptive(minimum: 150), spacing: 14)]

struct VetementsView: View {
    @Environment(Store.self) private var store
    @State private var filtre = "Tout"
    @State private var recherche = ""
    @State private var edit: Vetement?

    private var liste: [Vetement] {
        store.base.vetements.filter { v in
            (filtre == "Tout" || v.categorie == filtre || (filtre == "Favoris" && v.favori)) &&
            (recherche.isEmpty || "\(v.nom) \(v.marque) \(v.couleur)".localizedStandardContains(recherche))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(["Tout", "Favoris"] + categories, id: \.self) { c in
                            Button(c) { withAnimation(.bouncy) { filtre = c } }
                                .buttonStyle(.glass)
                                .opacity(filtre == c ? 1 : 0.55)
                        }
                    }.padding(.horizontal)
                }.scrollIndicators(.hidden)
                LazyVGrid(columns: grille, spacing: 14) {
                    ForEach(liste) { v in
                        Button { edit = v } label: {
                            VStack(alignment: .leading) {
                                Vignette(v: v)
                                Text(v.nom.isEmpty ? v.categorie : v.nom).font(.subheadline.bold()).lineLimit(1)
                                Text(v.marque).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                        .scrollTransition { c, p in c.scaleEffect(p.isIdentity ? 1 : 0.92) }
                    }
                }.padding()
            }
            .overlay {
                if liste.isEmpty {
                    ContentUnavailableView("Rien ici", systemImage: "hanger", description: Text("Touche + pour ajouter un vêtement."))
                }
            }
            .navigationTitle("Dressing")
            .searchable(text: $recherche)
            .toolbar { Button("Ajouter", systemImage: "plus") { edit = Vetement() } }
            .sheet(item: $edit) { VetementForm(v: $0) }
        }
    }
}

struct VetementForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var v: Vetement
    @State private var choix: PhotosPickerItem?
    @State private var camera = false

    var body: some View {
        NavigationStack {
            Form {
                Vignette(v: v).frame(maxHeight: 260).frame(maxWidth: .infinity)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Prendre une photo", systemImage: "camera") { camera = true }
                }
                PhotosPicker(selection: $choix, matching: .images) { Label("Choisir une photo", systemImage: "photo") }
                TextField("Nom", text: $v.nom)
                TextField("Marque", text: $v.marque)
                TextField("Couleur", text: $v.couleur)
                Picker("Catégorie", selection: $v.categorie) { ForEach(categories, id: \.self) { Text($0) } }
                Picker("Saison", selection: $v.saison) { ForEach(saisons, id: \.self) { Text($0) } }
                Toggle("Favori", isOn: $v.favori)
                Button("Supprimer", role: .destructive) {
                    store.base.vetements.removeAll { $0.id == v.id }
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("OK") { store.garder(v); dismiss() } }
            }
            .task(id: choix) {
                if let d = try? await choix?.loadTransferable(type: Data.self), let i = UIImage(data: d) { enregistrer(i) }
            }
            .fullScreenCover(isPresented: $camera) { Appareil { enregistrer($0) }.ignoresSafeArea() }
        }
    }

    private func enregistrer(_ i: UIImage) {
        let r = min(1, 900 / max(i.size.width, i.size.height))
        let taille = CGSize(width: i.size.width * r, height: i.size.height * r)
        let nom = UUID().uuidString + ".jpg"
        guard let d = i.preparingThumbnail(of: taille)?.jpegData(compressionQuality: 0.8),
              (try? d.write(to: dossier.appending(path: nom))) != nil else { return }
        v.photo = nom
    }
}

struct Appareil: UIViewControllerRepresentable {
    let pris: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(parent: self) }
    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: Appareil
        init(parent: Appareil) { self.parent = parent }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let i = info[.originalImage] as? UIImage { parent.pris(i) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { parent.dismiss() }
    }
}

struct Collage: View {
    let pieces: [Vetement]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
            ForEach(pieces) { Vignette(v: $0) }
        }
    }
}

struct TenuesView: View {
    @Environment(Store.self) private var store
    @State private var edit: Tenue?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16)], spacing: 16) {
                    ForEach(store.base.tenues) { t in
                        Button { edit = t } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Collage(pieces: store.pieces(t))
                                Text(t.nom.isEmpty ? "Tenue" : t.nom).font(.headline)
                                Text("Portée \(t.portee) fois").font(.caption).foregroundStyle(.secondary)
                            }
                            .padding()
                            .glassEffect(.regular, in: .rect(cornerRadius: 30))
                        }.buttonStyle(.plain)
                    }
                }.padding()
            }
            .navigationTitle("Tenues")
            .toolbar { Button("Créer", systemImage: "plus") { edit = Tenue() } }
            .sheet(item: $edit) { TenueForm(t: $0) }
        }
    }
}

struct TenueForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var t: Tenue
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Nom de la tenue", text: $t.nom).font(.title2).padding()
                        .glassEffect()
                    ForEach(categories, id: \.self) { c in
                        let liste = store.base.vetements.filter { $0.categorie == c }
                        if !liste.isEmpty {
                            Text(c).font(.headline)
                            ScrollView(.horizontal) {
                                HStack {
                                    ForEach(liste) { v in
                                        let pris = t.pieces.contains(v.id)
                                        Button {
                                            withAnimation(.bouncy) {
                                                if pris { t.pieces.removeAll { $0 == v.id } } else { t.pieces.append(v.id) }
                                            }
                                        } label: {
                                            Vignette(v: v).frame(width: 120)
                                                .overlay(alignment: .topTrailing) {
                                                    if pris { Image(systemName: "checkmark.circle.fill").font(.title2).padding(6) }
                                                }
                                                .scaleEffect(pris ? 1 : 0.9)
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    Button("Supprimer la tenue", role: .destructive) {
                        store.base.tenues.removeAll { $0.id == t.id }
                        dismiss()
                    }
                }.padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { store.garder(t); dismiss() }.disabled(t.pieces.isEmpty)
                }
            }
        }
    }
}

struct JourView: View {
    @Environment(Store.self) private var store
    @State private var idee = Tenue()
    @State private var saison = "Toute l'année"

    private func melanger() {
        let pieces = ["Hauts", "Bas", "Chaussures"].compactMap { c in
            store.base.vetements.filter {
                $0.categorie == c && (saison == "Toute l'année" || $0.saison == saison || $0.saison == "Toute l'année")
            }.randomElement()?.id
        }
        withAnimation(.bouncy) { idee = Tenue(nom: "Idée du jour", pieces: pieces) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Saison", selection: $saison) { ForEach(saisons, id: \.self) { Text($0) } }
                    Collage(pieces: store.pieces(idee)).id(idee.id).transition(.scale.combined(with: .opacity))
                    Button("Surprends-moi", systemImage: "shuffle", action: melanger)
                        .buttonStyle(.glassProminent).controlSize(.large)
                    if !idee.pieces.isEmpty {
                        Button("Je la porte et je la garde", systemImage: "checkmark") {
                            var t = idee; t.portee = 1; store.garder(t)
                        }.buttonStyle(.glass)
                    }
                    Text("\(store.base.vetements.count) vêtements, \(store.base.tenues.count) tenues")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: 500).frame(maxWidth: .infinity).padding()
            }
            .navigationTitle("Aujourd'hui")
        }
    }
}

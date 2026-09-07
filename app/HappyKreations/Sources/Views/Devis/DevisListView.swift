import SwiftUI

/// Liste des devis, filtrable par statut.
struct DevisListView: View {
    @EnvironmentObject var store: AppStore
    @State private var filtre: FiltreDevis = .enCours
    @State private var recherche = ""
    @State private var nouveau: Devis?

    enum FiltreDevis: String, CaseIterable, Identifiable {
        case enCours, acceptes, clos, tous
        var id: String { rawValue }
        var libelle: String {
            switch self {
            case .enCours:  return "En cours"
            case .acceptes: return "Acceptés"
            case .clos:     return "Clos"
            case .tous:     return "Tous"
            }
        }
        /// `nil` = pas de filtre sur le statut.
        func accepte(_ d: Devis) -> Bool {
            switch self {
            case .enCours:  return d.statut == .brouillon || d.statut == .envoye
            case .acceptes: return d.statut == .accepte
            case .clos:     return d.statut == .refuse || d.statut == .expire
            case .tous:     return true
            }
        }
    }

    var body: some View {
        List {
            Picker("Filtre", selection: $filtre) {
                ForEach(FiltreDevis.allCases) { f in Text(f.libelle).tag(f) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

            ForEach(filtres) { d in
                NavigationLink(destination: DevisEditView(devisId: d.id)) {
                    DevisRow(devis: d)
                }
            }

            if filtres.isEmpty {
                Text(store.devis.isEmpty
                     ? "Aucun devis. Touche + pour en créer un, ou pars d'une fiche produit."
                     : "Aucun devis dans cette catégorie.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Devis")
        .searchable(text: $recherche, prompt: "Rechercher")
        .toolbar {
            ToolbarItem {
                Button { nouveau = Devis.new() } label: {
                    Label("Nouveau devis", systemImage: "plus")
                }
            }
        }
        .sheet(item: $nouveau) { d in
            NavigationStack {
                DevisEditView(devisId: d.id, draft: d, isNew: true)
            }
        }
        .task { await store.loadDevis() }
        .refreshable { await store.loadDevis() }
    }

    private var filtres: [Devis] {
        let base = store.devis.filter { filtre.accepte($0) }
        guard !recherche.isEmpty else { return base }
        let s = recherche.lowercased()
        return base.filter { d in
            (d.numero ?? "").lowercased().contains(s)
            || (store.client(id: d.client_id)?.nom ?? "").lowercased().contains(s)
            || (d.type_evenement ?? "").lowercased().contains(s)
        }
    }
}

private struct DevisRow: View {
    @EnvironmentObject var store: AppStore
    let devis: Devis

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icone)
                .foregroundStyle(teinte)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(devis.reference).font(.headline)
                    Text(store.client(id: devis.client_id)?.nom ?? "Sans client")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    Text(statutLibelle)
                        .font(.caption2)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(teinte.opacity(0.15)))
                        .foregroundStyle(teinte)
                    if devis.statut == .envoye {
                        Text("valable jusqu'au \(devis.date_validite.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Text(devis.total, format: .currency(code: "EUR"))
                .font(.subheadline).bold()
        }
        .padding(.vertical, 4)
    }

    /// Un devis dont la date est passée mais que le balayage nocturne n'a pas
    /// encore basculé s'affiche déjà comme expiré, pour ne pas induire en erreur.
    private var statutLibelle: String {
        devis.estPerime ? "Expiré" : devis.statut.libelle
    }
    private var icone: String {
        if devis.estPerime { return "clock.badge.xmark" }
        switch devis.statut {
        case .brouillon: return "doc"
        case .envoye:    return "paperplane"
        case .accepte:   return "checkmark.seal.fill"
        case .refuse:    return "xmark.circle"
        case .expire:    return "clock.badge.xmark"
        }
    }
    private var teinte: Color {
        if devis.estPerime { return .orange }
        switch devis.statut {
        case .brouillon: return .gray
        case .envoye:    return .blue
        case .accepte:   return Color.hkSageDeep
        case .refuse:    return .red
        case .expire:    return .orange
        }
    }
}

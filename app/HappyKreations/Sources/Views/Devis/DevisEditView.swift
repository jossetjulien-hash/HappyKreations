import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Fiche devis : saisie, envoi, acceptation (→ conversion en commande), refus.
struct DevisEditView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let devisId: UUID
    @State var draft: Devis
    var isNew: Bool = false
    /// Lignes pré-remplies à la création (raccourci depuis une fiche produit).
    var lignesInitiales: [DevisLigne] = []
    /// Appelé après création — permet à la fiche produit d'enchaîner.
    var onCreated: ((Devis) -> Void)? = nil

    @State private var lignes: [DevisLigne] = []
    @State private var isLoading = false
    @State private var errorText: String?
    @State private var confirmerConversion = false
    @State private var nouveauClient: Client?

    init(devisId: UUID, draft: Devis? = nil, isNew: Bool = false,
         lignesInitiales: [DevisLigne] = [],
         onCreated: ((Devis) -> Void)? = nil) {
        self.devisId = devisId
        self._draft = State(initialValue: draft ?? Devis.new())
        self.isNew = isNew
        self.lignesInitiales = lignesInitiales
        self._lignes = State(initialValue: lignesInitiales)
        self.onCreated = onCreated
    }

    var body: some View {
        Form {
            sectionInfos
            sectionLignes
            sectionLivraison
            sectionTotaux
            sectionActions
            if !isNew { sectionDocuments }
        }
        .formStyle(.grouped)
        .navigationTitle(isNew ? "Nouveau devis" : draft.reference)
        .task { await load() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Créer" : "Enregistrer") { Task { await save() } }
                    .disabled(isLoading)
            }
            if isNew {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
            }
        }
        .overlay {
            if isLoading {
                ProgressView().padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .sheet(item: $nouveauClient) { c in
            NavigationStack {
                ClientEditView(clientId: c.id, draft: c, isNew: true) { created in
                    draft.client_id = created.id
                }
            }
        }
        .alert("Convertir en commande ?", isPresented: $confirmerConversion) {
            Button("Convertir") { Task { await convertir() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Le devis passera en « Accepté » et une commande sera créée en Brouillon avec le client, les lignes, la remise et la livraison.")
        }
        .alert("Erreur", isPresented: .init(get: { errorText != nil }, set: { _ in errorText = nil })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    // MARK: - Sections

    private var sectionInfos: some View {
        Section("Informations") {
            HStack {
                Picker("Client", selection: $draft.client_id) {
                    Text("— Aucun —").tag(UUID?.none)
                    ForEach(store.clients.filter { !$0.archived }) { c in
                        Text(c.nom).tag(Optional(c.id))
                    }
                }
                Button { nouveauClient = Client.new() } label: {
                    Image(systemName: "person.crop.circle.badge.plus")
                }
                .buttonStyle(.borderless)
                .help("Créer un nouveau client")
            }
            TextField("Type d'événement", text: Binding(
                get: { draft.type_evenement ?? "" },
                set: { draft.type_evenement = $0.isEmpty ? nil : $0 }))
            DatePicker("Date du devis", selection: $draft.date_devis, displayedComponents: .date)
            DatePicker("Valable jusqu'au", selection: $draft.date_validite,
                       in: draft.date_devis..., displayedComponents: .date)
            TextField("Notes", text: Binding(
                get: { draft.notes ?? "" },
                set: { draft.notes = $0.isEmpty ? nil : $0 }),
                axis: .vertical)
                .lineLimit(2...6)
        }
    }

    private var sectionLignes: some View {
        Section("Lignes") {
            ForEach($lignes) { $l in
                DevisLigneRow(ligne: $l)
            }
            .onDelete { idx in lignes.remove(atOffsets: idx) }
            Button {
                let p = store.produits.first
                lignes.append(DevisLigne(
                    id: UUID(), devis_id: devisId,
                    produit_id: p?.id, quantite: p?.qte_min ?? 1,
                    prix_unitaire: p?.prix_vente ?? 0, declinaison: nil))
            } label: { Label("Ajouter une ligne", systemImage: "plus") }
        }
    }

    private var sectionLivraison: some View {
        Section("Remise du produit") {
            Picker("Mode", selection: $draft.mode_remise) {
                ForEach(ModeRemise.allCases) { m in Text(m.libelle).tag(m) }
            }
            .pickerStyle(.segmented)
            .onChange(of: draft.mode_remise) { _, new in
                if new == .retrait {
                    draft.zone_livraison_id = nil
                    draft.frais_livraison = 0
                }
            }
            if draft.mode_remise == .livraison {
                let zones = store.zonesLivraison.filter { $0.actif && $0.tarif > 0 }
                Picker("Zone", selection: $draft.zone_livraison_id) {
                    Text("— Choisir —").tag(UUID?.none)
                    ForEach(zones) { z in
                        HStack {
                            Text(z.nom)
                            Spacer()
                            Text(z.tarif, format: .currency(code: "EUR"))
                                .foregroundStyle(.secondary)
                        }
                        .tag(Optional(z.id))
                    }
                }
                .onChange(of: draft.zone_livraison_id) { _, new in
                    draft.frais_livraison = store.zoneLivraison(id: new)?.tarif ?? 0
                }
                TextField("Adresse de livraison", text: Binding(
                    get: { draft.adresse_livraison ?? "" },
                    set: { draft.adresse_livraison = $0.isEmpty ? nil : $0 }),
                    axis: .vertical)
                    .lineLimit(1...3)
            }
        }
    }

    private var sectionTotaux: some View {
        Section("Totaux") {
            HStack { Text("Sous-total produits"); Spacer()
                Text(totalProduits, format: .currency(code: "EUR")).foregroundStyle(.secondary)
            }
            HStack {
                Text("Remise")
                Spacer()
                TextField("0", value: Binding(
                    get: { draft.remise ?? 0 },
                    set: { draft.remise = $0 > 0 ? $0 : nil }),
                    format: .number)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .frame(width: 90)
                Text("€")
            }
            if draft.frais_livraison > 0 {
                HStack { Text("Frais de livraison"); Spacer()
                    Text(draft.frais_livraison, format: .currency(code: "EUR"))
                        .foregroundStyle(.secondary)
                }
            }
            HStack { Text("Total"); Spacer()
                Text(totalCalcule, format: .currency(code: "EUR")).bold()
            }
        }
    }

    @ViewBuilder private var sectionActions: some View {
        if !isNew {
            Section {
                switch draft.statut {
                case .brouillon:
                    Button {
                        Task { await changerStatut(.envoye) }
                    } label: {
                        Label("Marquer comme envoyé", systemImage: "paperplane")
                    }
                    .disabled(lignes.isEmpty)
                case .envoye:
                    Button {
                        confirmerConversion = true
                    } label: {
                        Label("Accepté — convertir en commande", systemImage: "checkmark.seal")
                    }
                    Button(role: .destructive) {
                        Task { await changerStatut(.refuse) }
                    } label: {
                        Label("Marquer comme refusé", systemImage: "xmark.circle")
                    }
                case .accepte:
                    if let cid = draft.commande_id,
                       let cmd = store.commandes.first(where: { $0.id == cid }) {
                        NavigationLink(destination: CommandeEditView(commandeId: cmd.id)) {
                            Label("Voir la commande \(cmd.refCourte)", systemImage: "arrow.right.circle")
                        }
                    } else {
                        Text("Devis accepté et converti.").foregroundStyle(.secondary)
                    }
                case .refuse, .expire:
                    Button {
                        Task { await changerStatut(.envoye) }
                    } label: {
                        Label("Réactiver le devis", systemImage: "arrow.uturn.backward")
                    }
                }
            } header: {
                Text("Statut : \(draft.estPerime ? "Expiré" : draft.statut.libelle)")
            } footer: {
                if draft.statut == .envoye {
                    Text("Le devis passera automatiquement en « Expiré » après le \(draft.date_validite.formatted(date: .abbreviated, time: .omitted)).")
                }
            }
        }
    }

    private var sectionDocuments: some View {
        Section("Documents") {
            LabeledContent("Référence", value: draft.reference)
            if draft.numero == nil {
                Text("Le numéro définitif (D\(anneeCourante)-001) sera attribué à l'envoi.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button {
                partagerDevisPDF()
            } label: { Label("Devis PDF", systemImage: "doc.text") }
                .disabled(lignes.isEmpty)
        }
    }

    // MARK: - Calculs

    private var totalProduits: Double {
        lignes.reduce(0) { $0 + Double($1.quantite) * $1.prix_unitaire }
    }
    private var totalCalcule: Double {
        max(0, totalProduits - (draft.remise ?? 0)) + draft.frais_livraison
    }
    private var anneeCourante: Int {
        Calendar.current.component(.year, from: Date())
    }

    // MARK: - Persistance

    private func load() async {
        guard !isNew else { return }
        if let d = store.devis.first(where: { $0.id == devisId }) { draft = d }
        do {
            lignes = try await store.repo.lignes(forDevis: devisId)
        } catch { errorText = error.localizedDescription }
    }

    private func save() async {
        isLoading = true
        defer { isLoading = false }
        var d = draft
        d.total = totalCalcule
        d.updated_at = Date()
        do {
            if isNew {
                let cree: Devis = try await store.repo.insert("devis", d)
                for var l in lignes {
                    l.devis_id = cree.id
                    _ = try await store.repo.insert("devis_ligne", l)
                }
                await store.loadDevis()
                onCreated?(cree)
                dismiss()
            } else {
                _ = try await store.repo.update("devis", d, id: d.id)
                // Remplace les lignes : on supprime celles retirées, on upsert le reste.
                let serveur = try await store.repo.lignes(forDevis: d.id)
                for l in serveur where !lignes.contains(where: { $0.id == l.id }) {
                    try await store.repo.delete("devis_ligne", id: l.id)
                }
                for l in lignes { _ = try await store.repo.upsert("devis_ligne", l) }
                await store.loadDevis()
                draft = store.devis.first(where: { $0.id == d.id }) ?? d
            }
        } catch { errorText = error.localizedDescription }
    }

    private func changerStatut(_ statut: StatutDevis) async {
        isLoading = true
        defer { isLoading = false }
        var d = draft
        d.statut = statut
        d.total = totalCalcule
        if statut == .envoye && d.envoye_at == nil { d.envoye_at = Date() }
        d.updated_at = Date()
        do {
            _ = try await store.repo.update("devis", d, id: d.id)
            await store.loadDevis()
            // Recharge : le numéro définitif est attribué par la BDD à l'envoi.
            draft = store.devis.first(where: { $0.id == d.id }) ?? d
        } catch { errorText = error.localizedDescription }
    }

    private func convertir() async {
        isLoading = true
        defer { isLoading = false }
        do {
            // Enregistre d'abord : la conversion lit le devis en base, pas le
            // brouillon à l'écran.
            await save()
            _ = try await store.repo.convertirDevisEnCommande(devisId)
            await store.loadDevis()
            await store.loadCommandes()
            draft = store.devis.first(where: { $0.id == devisId }) ?? draft
        } catch { errorText = "Conversion : \(error.localizedDescription)" }
    }

    // MARK: - PDF

    /// Réutilise le générateur PDF des commandes en projetant le devis dessus,
    /// plutôt que de dupliquer toute la mise en page.
    private func partagerDevisPDF() {
        let atelier = CommandeExport.Atelier.from(config: store.config)
        let commandeFictive = Commande(
            id: draft.id, client_id: draft.client_id, canal: .manuel,
            type_evenement: draft.type_evenement,
            date_evenement: draft.date_evenement,
            date_retrait: nil, statut: .brouillon,
            total: totalCalcule,
            acompte: 0,
            notes: draft.notes,
            mode_remise: draft.mode_remise,
            zone_livraison_id: draft.zone_livraison_id,
            frais_livraison: draft.frais_livraison)
        let lignesFictives = lignes.compactMap { l -> CommandeLigne? in
            guard let pid = l.produit_id else { return nil }
            return CommandeLigne(id: l.id, commande_id: draft.id, produit_id: pid,
                                 quantite: l.quantite, prix_unitaire: l.prix_unitaire,
                                 declinaison: l.declinaison)
        }
        guard let url = CommandeExport.generateDevisPDF(
            commande: commandeFictive,
            client: store.client(id: draft.client_id),
            lignes: lignesFictives,
            produit: { store.produit(id: $0) },
            atelier: atelier
        ) else {
            errorText = "Aucune ligne exploitable dans le devis."
            return
        }
        partagerFichier(url)
    }

    private func partagerFichier(_ url: URL) {
        #if os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent
        if panel.runModal() == .OK, let dest = panel.url {
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: url, to: dest)
        }
        #else
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let rootVC = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        rootVC?.present(av, animated: true)
        #endif
    }
}

private struct DevisLigneRow: View {
    @EnvironmentObject var store: AppStore
    @Binding var ligne: DevisLigne

    var body: some View {
        VStack(spacing: 6) {
            Picker("Produit", selection: $ligne.produit_id) {
                Text("— Choisir —").tag(UUID?.none)
                ForEach(store.produits) { p in
                    Text(p.nom.isEmpty ? "(Produit sans nom)" : p.nom).tag(Optional(p.id))
                }
            }
            .onChange(of: ligne.produit_id) { _, new in
                guard let pid = new, let p = store.produit(id: pid) else { return }
                ligne.prix_unitaire = p.prix_vente
                if let min = p.qte_min, ligne.quantite < min { ligne.quantite = min }
            }
            HStack {
                Text("Quantité")
                Spacer()
                TextField("", value: $ligne.quantite, format: .number)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .frame(width: 80)
                Stepper("", value: $ligne.quantite, in: 1...9999).labelsHidden()
            }
            HStack {
                Text("Prix unit.")
                Spacer()
                TextField("", value: $ligne.prix_unitaire, format: .number)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .frame(width: 100)
                Text("€")
            }
            if let pid = ligne.produit_id, let p = store.produit(id: pid),
               !p.declinaisons.isEmpty {
                Picker("Parfum", selection: Binding(
                    get: { ligne.declinaison ?? "" },
                    set: { ligne.declinaison = $0.isEmpty ? nil : $0 })) {
                    Text("—").tag("")
                    ForEach(p.declinaisons, id: \.self) { d in Text(d).tag(d) }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

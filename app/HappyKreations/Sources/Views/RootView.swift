import SwiftUI
import CoreSpotlight

enum AppSection: String, CaseIterable, Identifiable {
    case dashboard, commandes, devis, inbox, agenda, stock, recettes, fournisseurs, clients, stats, codesPromo, temoignages, reglages
    var id: String { rawValue }

    var label: String {
        switch self {
        case .dashboard:    return "Tableau de bord"
        case .commandes:    return "Commandes"
        case .devis:        return "Devis"
        case .inbox:        return "Boîte de réception"
        case .agenda:       return "Agenda"
        case .stock:        return "Stock"
        case .recettes:     return "Catalogue produits"
        case .fournisseurs: return "Fournisseurs"
        case .clients:      return "Clients"
        case .stats:        return "Statistiques"
        case .codesPromo:   return "Codes promo"
        case .temoignages:  return "Témoignages"
        case .reglages:     return "Réglages"
        }
    }

    var icon: String {
        switch self {
        case .dashboard:    return "rectangle.3.group"
        case .commandes:    return "list.bullet.rectangle"
        case .devis:        return "doc.text"
        case .inbox:        return "tray.and.arrow.down"
        case .agenda:       return "calendar"
        case .stock:        return "shippingbox"
        case .recettes:     return "list.clipboard"
        case .fournisseurs: return "person.2"
        case .clients:      return "person.crop.circle"
        case .stats:        return "chart.bar.xaxis"
        case .codesPromo:   return "tag.fill"
        case .temoignages:  return "quote.bubble"
        case .reglages:     return "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var auth: AuthStore
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: AppSection = .dashboard

    var body: some View {
        Group {
            if !auth.isAuthenticated {
                LoginView()
            } else if auth.requiresBiometric {
                LockScreenView()
            } else {
                mainView
                    .task {
                        await store.loadAll()
                        store.startRealtime()
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { auth.lock() }
        }
        // Réception d'un tap depuis Spotlight : route vers la bonne section.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            handleSpotlight(activity)
        }
    }

    /// Décode l'identifiant Spotlight pour basculer sur la section correspondante.
    private func handleSpotlight(_ activity: NSUserActivity) {
        guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
        else { return }
        if identifier.hasPrefix("\(SpotlightIndexer.kindCommande):") {
            selection = .commandes
        } else if identifier.hasPrefix("\(SpotlightIndexer.kindClient):") {
            selection = .clients
        }
    }

    @ViewBuilder
    private var mainView: some View {
        #if os(macOS)
        NavigationSplitView {
            List(AppSection.allCases, selection: $selection) { s in
                NavigationLink(value: s) {
                    Label(s.label, systemImage: s.icon)
                }
            }
            .navigationTitle(AppConfig.appName)
            .frame(minWidth: 200)
        } detail: {
            NavigationStack {
                sectionView(selection)
            }
            .id(selection)
        }
        #else
        TabView(selection: $selection) {
            ForEach(primaryTabs) { s in
                NavigationStack { sectionView(s) }
                    .tabItem { Label(s.label, systemImage: s.icon) }
                    .tag(s)
            }
            NavigationStack {
                List {
                    ForEach(secondaryTabs) { s in
                        NavigationLink(destination: sectionView(s)) {
                            Label(s.label, systemImage: s.icon)
                        }
                    }
                }
                .navigationTitle("Plus")
            }
            .tabItem { Label("Plus", systemImage: "ellipsis.circle") }
            .tag(AppSection.reglages)
        }
        #endif
    }

    private let primaryTabs: [AppSection] = [.dashboard, .commandes, .devis, .agenda]
    private let secondaryTabs: [AppSection] = [.inbox, .stock, .recettes, .fournisseurs, .clients, .stats, .codesPromo, .temoignages, .reglages]

    @ViewBuilder
    private func sectionView(_ section: AppSection) -> some View {
        switch section {
        case .dashboard:    DashboardView(selection: $selection)
        case .commandes:    CommandesListView()
        case .devis:        DevisListView()
        case .inbox:        InboxView()
        case .agenda:       AgendaView()
        case .stock:        MatieresListView()
        case .recettes:     RecettesListView()
        case .fournisseurs: FournisseursListView()
        case .clients:      ClientsListView()
        case .stats:        StatsView()
        case .codesPromo:   CodesPromoView()
        case .temoignages:  TemoignagesListView()
        case .reglages:     ReglagesView()
        }
    }
}

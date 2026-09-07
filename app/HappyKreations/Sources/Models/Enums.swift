import Foundation

// NB : `CategorieProduit` n'est plus un enum figé — c'est désormais un struct
// dans Models.swift adossé à la table `categorie_produit`, éditable depuis
// Réglages → Catégories de produits.

enum CanalCommande: String, Codable, CaseIterable, Identifiable {
    case formulaire, messenger, email, manuel
    case marketplace, instagram, whatsapp, sms
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .formulaire:  return "Formulaire en ligne"
        case .messenger:   return "Messenger"
        case .email:       return "Email"
        case .manuel:      return "Saisie manuelle"
        case .marketplace: return "Marketplace"
        case .instagram:   return "Instagram"
        case .whatsapp:    return "WhatsApp"
        case .sms:         return "SMS"
        }
    }

    /// SF Symbol pour l'affichage compact dans la liste de la Boîte de réception.
    var icone: String {
        switch self {
        case .formulaire:  return "globe"
        case .messenger:   return "bubble.left.fill"
        case .email:       return "envelope.fill"
        case .manuel:      return "pencil"
        case .marketplace: return "storefront"
        case .instagram:   return "camera.fill"
        case .whatsapp:    return "phone.bubble.fill"
        case .sms:         return "message.fill"
        }
    }
}

enum StatutDevis: String, Codable, CaseIterable, Identifiable {
    case brouillon, envoye, accepte, refuse, expire
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .brouillon: return "Brouillon"
        case .envoye:    return "Envoyé"
        case .accepte:   return "Accepté"
        case .refuse:    return "Refusé"
        case .expire:    return "Expiré"
        }
    }
    var ordre: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

enum StatutCommande: String, Codable, CaseIterable, Identifiable {
    case brouillon, a_confirmer, confirmee, en_production, prete, livree, soldee, annulee
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .brouillon:     return "Brouillon"
        case .a_confirmer:   return "À confirmer"
        case .confirmee:     return "Confirmée"
        case .en_production: return "En production"
        case .prete:         return "Prête"
        case .livree:        return "Livrée"
        case .soldee:        return "Soldée"
        case .annulee:       return "Annulée"
        }
    }
    var ordre: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

enum MoyenPaiement: String, Codable, CaseIterable, Identifiable {
    case stripe, especes, virement, autre
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .stripe:   return "Stripe"
        case .especes:  return "Espèces"
        case .virement: return "Virement"
        case .autre:    return "Autre"
        }
    }
}

enum StatutPaiement: String, Codable, CaseIterable, Identifiable {
    case en_attente, reussi, rembourse, echoue
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .en_attente: return "En attente"
        case .reussi:     return "Réussi"
        case .rembourse:  return "Remboursé"
        case .echoue:     return "Échoué"
        }
    }
}

enum TypeMouvement: String, Codable, CaseIterable, Identifiable {
    case entree, sortie, ajustement
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .entree:     return "Entrée"
        case .sortie:     return "Sortie"
        case .ajustement: return "Ajustement"
        }
    }
}

enum StatutReappro: String, Codable, CaseIterable, Identifiable {
    case brouillon, envoye, recu
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .brouillon: return "Brouillon"
        case .envoye:    return "Envoyé"
        case .recu:      return "Reçu"
        }
    }
}

enum StatutEntrante: String, Codable, CaseIterable, Identifiable {
    case a_valider, importee, ignoree
    var id: String { rawValue }
    var libelle: String {
        switch self {
        case .a_valider: return "À valider"
        case .importee:  return "Importée"
        case .ignoree:   return "Ignorée"
        }
    }
}

import Noyau
import SwiftUI

/// Les papiers de la société : ce que le cabinet lui demande, ce qu'il doit signer, puis tout ce qu'il peut envoyer d'un doigt.
struct PochetteDocuments: View {
    let espace: Espace
    @State private var cherche = ""

    private var encre: Color { Pochette.documents.encre }

    var body: some View {
        Defile {
            VStack(spacing: 12) {
                if !espace.voitTout {
                    demandes
                    CarteVide(titre: Textes.Papiers.reserve, texte: Textes.Papiers.reserveSous)
                } else {
                    if !espace.documents.documents.isEmpty { ChampRecherche(invite: Textes.Accueil.chercher, texte: $cherche) }
                    if cherche.simplifie.split(separator: " ").isEmpty { tout } else { resultats }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 22)
        }
    }

    @ViewBuilder private var tout: some View {
        demandes
        lettres
        documents
        if let g = espace.gestion, !g.lots.isEmpty { QuiDemande(espace: espace, lots: g.lots) }
        bulletins
        Carte {
            LigneGenre(genre: .courrier, nom: Textes.Papiers.courrier, sous: Textes.Pochettes.courrierSous) { espace.photographier(.courrier) }
        }
        .padding(.top, 4)
    }

    // MARK: Ce qu'on attend de lui

    @ViewBuilder private var demandes: some View {
        let dus = (espace.mois?.fournisseurs ?? []).filter { $0.nature == .document }
        if !dus.isEmpty {
            TitrePoche(texte: Textes.Accueil.vousDemande, encre: encre)
            ForEach(dus) { f in
                ForEach(f.paiements) { p in DocumentDemande(espace: espace, document: f, paiement: p) }
            }
        }
    }

    /// La lettre à lire en entier, puis à signer. Une fois signée, elle reste là.
    @ViewBuilder private var lettres: some View {
        if let g = espace.gestion, !g.signatures.isEmpty {
            Lignes(g.signatures.filter { $0.signeLe == nil } + g.signatures.filter { $0.signeLe != nil }) { s in
                LigneLettre(nom: s.nom, sous: s.signeLe.map { Textes.Signature.signee(Textes.quand($0, aujourdhui: espace.aujourdhui)) } ?? Textes.Accueil.aLireEntier, signee: s.signeLe != nil) {
                    espace.eclairer(.signature(s.id))
                }
            }
        }
    }

    // MARK: Ce qu'il peut envoyer

    @ViewBuilder private var documents: some View {
        let d = espace.documents, prets = d.documents.filter(\.pret)
        if d.documents.isEmpty { CarteVide(titre: Textes.Papiers.videTitre, texte: Textes.Papiers.vide(espace.collaborateur)) }
        if !prets.isEmpty {
            TitrePoche(texte: Textes.Papiers.prets, encre: encre).padding(.top, 8)
            Lignes(prets) { LigneDocument(espace: espace, document: $0, pret: true) }
        }
        if !d.documents.isEmpty, !d.rayons.isEmpty {
            TitrePoche(texte: Textes.Papiers.vos, encre: encre).padding(.top, 8)
            Lignes(d.rayons) { r in LigneGenre(genre: Genre(rayon: r.id), nom: r.nom, sous: r.sous) { espace.ouvrir(.rayon(r.id)) } }
        }
    }

    @ViewBuilder private var bulletins: some View {
        if let e = espace.equipe, !e.salaries.isEmpty {
            Carte {
                LigneGenre(genre: .equipe, nom: Textes.Equipe.bulletins(e.bulletins), sous: Textes.Equipe.prets(e.salaries.count)) { espace.ouvrir(.bulletins) }
            }
        }
    }

    // MARK: Ce qu'il cherche

    @ViewBuilder private var resultats: some View {
        let mots = cherche.simplifie.split(separator: " ").map(String.init)
        let la = espace.documents.documents.filter { d in
            let ou = (d.nom + " " + d.sous).simplifie
            return mots.allSatisfy { ou.contains($0) }
        }
        if la.isEmpty {
            Text(Textes.Pochettes.rienTrouve).texte(17, .medium, encre)
                .padding(.horizontal, 6)
                .padding(.top, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Lignes(la) { LigneDocument(espace: espace, document: $0) }
        }
    }
}

// MARK: Une demande du cabinet

/// Un Kbis, une attestation : pourquoi le cabinet le demande, et de quoi l'envoyer tout de suite.
private struct DocumentDemande: View {
    let espace: Espace
    let document: Fournisseur
    let paiement: Paiement

    var body: some View {
        let manque = paiement.etat == nil, but = Prise.But.papier(paiement.id)
        Carte {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 13) {
                    PastilleGenre(.document)
                    NomEtSous(nom: document.nom, sous: manque ? pourquoi : espace.suite(paiement.etat, .document, de: paiement.id) ?? "", couleur: paiement.estRecu ? .arrive : .encreDouce)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                if manque {
                    BoutonsPoche(parts: [1, 1, 1.35]) {
                        Button(Textes.Accueil.photo) { espace.photographier(but) }.buttonStyle(BoutonPoche.fonce).accessibilityHint(document.nom)
                        Button(Textes.Accueil.fichier) { espace.choisir(.fichiers, pour: but) }.buttonStyle(BoutonPoche.clair).accessibilityHint(document.nom)
                        if espace.peutDireNon(.document) {
                            Button(Textes.Factures.pasLa) { espace.montrer(.sansPapier(paiement.id)) }.buttonStyle(BoutonPoche.clair).accessibilityHint(document.nom)
                        }
                    }
                } else if paiement.estExplique, espace.voitTout {
                    Button(Textes.changer) { espace.changer(paiement.id) }.buttonStyle(BoutonPoche.clair).accessibilityHint(document.nom)
                }
            }
            .padding(14)
        }
    }

    /// Ce que le cabinet en dit, en entier. Sinon, qui le demande.
    private var pourquoi: String { document.mot ?? (document.ou.isEmpty ? Textes.Factures.demande(par: espace.collaborateur) : document.ou) }
}

/// Toute la ligne se touche : la lettre s'ouvre, et se signe à la fin.
private struct LigneLettre: View {
    let nom: String
    let sous: String
    let signee: Bool
    let ouvrir: () -> Void

    var body: some View {
        Button(action: ouvrir) {
            HStack(spacing: 13) {
                Image(systemName: (signee ? Icone.coche : .crayon).rawValue).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(signee ? Color(0x0C8F72) : .rose, in: .rect(cornerRadius: 13))
                    .accessibilityHidden(true)
                NomEtSous(nom: nom, sous: sous)
                Spacer(minLength: 0)
                Chevron()
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .frame(minHeight: 68)
        }
        .buttonStyle(BoutonLigne())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Les documents

/// Un document : on touche la ligne pour le lire, la flèche pour l'envoyer.
private struct LigneDocument: View {
    let espace: Espace
    let document: DocumentClient
    var pret = false

    var body: some View {
        HStack(spacing: 0) {
            Button { espace.eclairer(.document(document.id)) } label: {
                HStack(spacing: 12) {
                    if pret { PointVert() }
                    NomEtSous(nom: document.nom, sous: document.sous)
                    Spacer(minLength: 0)
                }
                .padding(.leading, pret ? 12 : 16)
                .padding(.vertical, 8)
                .frame(minHeight: 66)
            }
            .buttonStyle(BoutonLigne())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            Group {
                if document.fichier == true {
                    Button { Task { await espace.partager([(nom: document.nom, piece: PieceRangee.document(document.id))]) } } label: { fleche }.disabled(espace.occupe)
                } else if espace.exemple {
                    ShareLink(item: PapierAEnvoyer(Feuillet(document)), preview: SharePreview(document.nom)) { fleche }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Textes.Papiers.partager(document.nom))
        }
    }

    private var fleche: some View {
        Image(systemName: Icone.partager.rawValue).font(.system(size: 18, weight: .medium)).foregroundStyle(Color.lien)
            .frame(width: 56, height: 66)
            .contentShape(.rect)
    }
}

struct PageRayon: View {
    let espace: Espace
    let id: Rayon.ID

    var body: some View {
        let d = espace.documents
        if let r = d.rayons.first(where: { $0.id == id }) {
            let la = d.documents.filter { $0.rayon == id }
            Feuille {
                EnTetePage(titre: r.nom) { espace.revenir() }
                if la.isEmpty {
                    Text(Textes.Papiers.rayonVide).texte(15, .regular, .gris).padding(.leading, 4)
                } else {
                    Lignes(la) { LigneDocument(espace: espace, document: $0) }
                }
            }
            .basLibre()
        }
    }
}

private extension Genre {
    /// Un rayon ajouté plus tard par le cabinet garde un dessin.
    init(rayon: Rayon.ID) {
        self = switch rayon {
        case "comptes": .echeance
        case "contrats": .achat
        case "equipe": .equipe
        default: .societe
        }
    }
}

/// Ce que le téléphone a compris d'un papier. L'agent du cabinet relit toujours l'original : ceci sert à répondre tout de suite.
public struct Lecture: Codable, Hashable, Sendable {
    public var nature: Nature
    public var fournisseur: String?
    /// Le début de la période, pour un relevé ou un ticket Z. `jour` en est la fin.
    public var debut: Jour?
    public var jour: Jour?
    public var montant: Montant?
    public var tva: Montant?
    public var numero: String?
    /// Où en est le papier, s'il a plusieurs pages.
    public var folio = Folio()
    /// Quel document c'est, et les mots qu'il porte : de quoi retrouver la demande du cabinet. Vide pour un achat.
    public var sorte: SorteDeDocument?
    var dits: Set<String> = []

    private enum CodingKeys: String, CodingKey {
        case nature, fournisseur, debut, jour, montant, tva, numero
    }

    public init(nature: Nature, fournisseur: String? = nil, debut: Jour? = nil, jour: Jour? = nil, montant: Montant? = nil, tva: Montant? = nil, numero: String? = nil) {
        self.nature = nature
        self.fournisseur = fournisseur
        self.debut = debut
        self.jour = jour
        self.montant = montant
        self.tva = tva
        self.numero = numero
    }

    /// Les quatre mentions sans lesquelles un papier ne vaut pas facture.
    public enum Mention: Int, Hashable, Sendable, CaseIterable, Identifiable {
        case date, numero, montant, tva
        public var id: Int { rawValue }
    }

    public func contient(_ m: Mention) -> Bool {
        switch m {
        case .date: jour != nil
        case .numero: numero != nil
        case .montant: montant != nil
        case .tva: tva != nil
        }
    }

    public var absentes: [Mention] { Mention.allCases.filter { !contient($0) } }

    /// Il y a un montant, ou il dit lui-même ce qu'il est. Sinon, c'est peut-être un livre posé sur la table.
    public var reconnue: Bool { nature != .ticket || montant != nil }

    public var couvreUnMois: Bool { Self.couvreUnMois(nature, debut, jour) }
    /// Le mois d'un relevé ou d'un ticket Z.
    public var mois: Jour? { jour.map { nature.duMois ? Jour.mois(de: debut, a: $0) : $0 } }
}

extension Papier {
    public var couvreUnMois: Bool { Lecture.couvreUnMois(nature, debut, jour) }
    public var mois: Jour { nature.duMois ? Jour.mois(de: debut, a: jour) : jour }
}

extension Lecture {
    /// Comprend un papier à partir de ses lignes, de haut en bas. `connus` : les fournisseurs attendus.
    public init(lignes: [String], connus: [String] = []) {
        // Les vieilles caisses écrivent encore T.V.A. et T.T.C.
        let plates = lignes.map { $0.simplifie.replacing("t.v.a", with: "tva").replacing("t.t.c", with: "ttc") }
        let tout = plates.joined(separator: "\n"), mots = plates.map(\.mots)
        let dit = { (mots: [String]) in mots.contains { tout.contains($0) } }

        tva = Self.tva(plates)
        numero = Self.numero(lignes)
        jour = lignes.lazy.compactMap { Jour(lu: $0) }.first
        let total = Self.total(plates)
        if let lu = total ?? plates.flatMap(Self.sommes).max() { montant = Self.verifier(lu, tva, plates) }
        fournisseur = Self.fournisseur(lignes, connus: connus)
        let titre = SorteDeDocument.lire(mots)

        nature = if dit(["releve de compte", "releve bancaire", "releve de votre compte", "extrait de compte", "extrait de votre compte"]) {
            .releve
        } else if Self.estTicketZ(plates) {
            .ticketZ
        } else if let titre, !titre.sorte.estUneLettre, tva ?? .zero == .zero, !(titre.sorte.naPasDeTotal && total != nil), !Self.estUnAchat(mots, avant: titre.rang) {
            .document
        } else if dit(["impots", "finances publiques", "urssaf"]), dit(["rappel", "avis", "mise en demeure", "relance"]) {
            .courrier
        } else if dit(["facture"]) {
            .facture
        } else if dit(["devis"]) {
            .devis
        } else if tva == nil, dit(["carte bancaire", "ticket client", "a conserver", "sans contact", "debit"]) {
            .ticketCarte
        } else {
            .ticket
        }

        folio = Folio(lignes: plates, sansTotal: nature == .facture && total == nil)
        if let titre, nature == .document || (nature == .courrier && titre.sorte.estUneLettre) { (sorte, dits) = (titre.sorte, Set(mots.joined())) }
        // Ni la date ni le montant d'un document ne se lisent : sur un Kbis, ce sont ceux d'une naissance et d'un capital.
        if nature == .document, let sorte { (fournisseur, jour, montant, tva, numero) = (Textes.Envoi.nom(sorte), nil, nil, nil, nil) }
        guard nature.duMois else { return }
        if let p = Self.periode(plates, releve: nature == .releve) { (debut, jour) = (p.debut, p.fin) }
        // Un relevé n'a pas de total à lui, et un ticket Z porte le nom du client.
        if nature == .releve { (montant, tva) = (nil, nil) } else { fournisseur = nil }
    }

    /// Une facture parle aussi d'un contrat ou d'une attestation : elle a dit son nom avant. Un avis d'échéance, une quittance, une amende se paient.
    private static func estUnAchat(_ lignes: [[String]], avant titre: Int) -> Bool {
        let aPayer = [" net a payer ", " avis d echeance ", " quittance ", " appel de ", " contravention ", " amende forfaitaire ", " post stationnement "]
        let dits = lignes.map { " " + $0.joined(separator: " ") + " " }
        return dits.prefix(titre + 1).contains { l in ["facture", " devis "].contains { l.contains($0) } }
            || dits.contains { l in aPayer.contains { l.contains($0) } }
    }

    // MARK: Tout un mois

    /// La caisse fait son total : « Ticket Z », « Z de caisse », « Clôture mensuelle ». Le ticket X n'est qu'un point en cours de route.
    private static func estTicketZ(_ lignes: [String]) -> Bool {
        let dits = lignes.map { " " + $0.mots.joined(separator: " ") + " " }
        let ou = { (phrases: [String]) in dits.firstIndex { l in phrases.contains { l.contains(" \($0) ") } } }
        let facture = dits.firstIndex { $0.contains("facture") }
        // Son titre est en haut. Une facture du réparateur de caisse peut en parler, mais plus bas.
        if let titre = ou(["ticket z", "rapport z", "cloture z", "caisse z", "z de caisse", "z caisse", "z journalier", "z mensuel", "z du jour", "z du mois"]) {
            return facture.map { titre < $0 } ?? true
        }
        // Un ticket d'achat porte parfois « Z 0412 » tout en bas : il remercie, une caisse qui se ferme ne remercie personne.
        return facture == nil && ou(["merci", "a bientot", "rendu"]) == nil
            && ou(["z n", "n z", "no z", "numero z", "cloture mensuelle", "cloture journaliere", "cloture de caisse", "cloture du jour", "cloture du mois"]) != nil
    }

    /// La période écrite sur le papier. Sur un relevé qui ne la dit pas, c'est le mois qui revient le plus.
    static func periode(_ lignes: [String], releve: Bool) -> (debut: Jour?, fin: Jour)? {
        for (i, ligne) in lignes.enumerated() {
            if let p = duAu(ligne) { return p }
            // « Du 01/12/2026 », et dessous « Au 31/12/2026 »
            guard i + 1 < lignes.count, !Set(ligne.mots).isDisjoint(with: ["du", "debut"]), !Set(lignes[i + 1].mots).isDisjoint(with: ["au", "fin"]),
                  let debut = Jour(lu: ligne), let fin = Jour(lu: lignes[i + 1]), debut <= fin else { continue }
            return (debut, fin)
        }
        if let fin = lignes.compactMap({ $0.mots.contains("au") ? Jour(lu: $0) : nil }).max() { return (nil, fin) }
        for ligne in lignes {
            let mots = ligne.mots
            // « Décembre 2026 », mais pas « édité le 3 janvier 2027 »
            for i in mots.indices.dropLast() where i == 0 || Jour.lireNumero(mots[i - 1]) == nil {
                guard mots[i + 1].count == 4, let mois = Jour.mois(nomme: mots[i]), let annee = Int(mots[i + 1]), let fin = Jour.fin(duMois: mois, annee) else { continue }
                return (Jour(annee: annee, mois: mois, jour: 1), fin)
            }
        }
        guard releve else {
            // « Clôture mensuelle », sans période : elle sort le dernier soir du mois, ou dans les semaines qui suivent.
            guard lignes.contains(where: { l in ["mensuel", "du mois"].contains { l.contains($0) } }), let sorti = lignes.lazy.compactMap({ Jour(lu: $0) }).first else { return nil }
            let fin = Jour.dernierMoisFini(le: sorti)
            return (Jour(annee: fin.annee, mois: fin.mois, jour: 1), fin)
        }
        let jours = lignes.flatMap { Jour.tous(dans: $0) }, parMois = Dictionary(grouping: jours) { $0.annee * 12 + $0.mois }
        guard let plus = parMois.values.max(by: { $0.count < $1.count }), plus.count >= 3, plus.count * 10 >= jours.count * 6, let un = plus.first,
              let fin = Jour.fin(duMois: un.mois, un.annee) else { return nil }
        return (nil, fin)
    }

    /// « du 01/12/2026 au 31/12/2026 », « du 1er au 31 décembre 2026 », « du 1er décembre au 31 décembre 2026 »
    private static func duAu(_ ligne: String) -> (debut: Jour?, fin: Jour)? {
        let jours = Jour.tous(dans: ligne), mots = ligne.mots
        guard let fin = jours.last, let au = mots.firstIndex(of: "au") else { return nil }
        if jours.count == 2 { return jours[0] <= fin ? (jours[0], fin) : nil }
        guard jours.count == 1, let du = mots.firstIndex(of: "du"), [2, 3].contains(au - du), let numero = Jour.lireNumero(mots[du + 1]),
              let mois = au - du == 2 ? fin.mois : Jour.mois(nomme: mots[du + 2]),
              let debut = Jour(annee: mois > fin.mois ? fin.annee - 1 : fin.annee, mois: mois, jour: numero), debut <= fin else { return nil }
        return (debut, fin)
    }

    /// Tout un mois, et pas un seul soir : un ticket Z se sort aussi chaque jour, et des banques envoient un relevé par quinzaine.
    static func couvreUnMois(_ nature: Nature, _ debut: Jour?, _ fin: Jour?) -> Bool {
        guard nature.duMois, let fin else { return false }
        return debut.map { fin.depuis($0) >= 19 } ?? (nature == .releve)
    }

    // MARK: Le montant

    /// Le total écrit sur le papier. « À reporter » et « Total de la page » ne sont que ceux d'un bout.
    private static func total(_ lignes: [String]) -> Montant? {
        let sources = [["total ttc", "net a payer", "montant ttc", "total a payer", "ttc"], ["total"], ["montant", "a payer"]]
        for (rang, mots) in sources.enumerated() {
            for (i, ligne) in lignes.enumerated().reversed() where mots.contains(where: { ligne.contains($0) }) {
                if ligne.contains("report") || ligne.mots.contains("page") { continue }
                if rang > 0, ["ht", "hors", "tva", "sous"].contains(where: { ligne.mots.contains($0) }) { continue }
                // Le montant est au bout de la ligne, ou juste dessous.
                if let m = sommes(ligne).last ?? (i + 1 < lignes.count ? sommes(lignes[i + 1]).first : nil) { return m }
            }
        }
        return nil
    }

    /// Le bord du papier se lit parfois comme un « 1 » collé au total : 13 822,40 pour 3 822,40. On ne l'enlève que si tout le reste du papier le dit.
    private static func verifier(_ lu: Montant, _ tva: Montant?, _ lignes: [String]) -> Montant {
        let euros = String(lu.centimes / 100), sommes = lignes.flatMap(Self.sommes)
        guard euros.hasPrefix("1"), let reste = Int(euros.dropFirst()), reste > 0, String(reste).count == euros.count - 1,
              sommes.count(where: { $0 == lu }) < 2, !tient(lu, tva, lignes, sommes) else { return lu }
        let sans = Montant(centimes: reste * 100 + lu.centimes % 100)
        return tient(sans, tva, lignes, sommes) ? sans : lu
    }

    /// Ce total va avec sa taxe, ou avec ce qui a été payé.
    private static func tient(_ total: Montant, _ tva: Montant?, _ lignes: [String], _ sommes: [Montant]) -> Bool {
        if let tva, tva > .zero {
            // À 20, 10, 5,5 et 2,1 %. Une taxe arrondie au centime ne rend pas son total au centime près.
            let taux = [(6, 1, 3), (11, 1, 6), (211, 11, 10), (1_021, 21, 25)]
            if sommes.contains(where: { $0 + tva == total }) || taux.contains(where: { abs(tva.centimes * $0.0 / $0.1 - total.centimes) <= $0.2 }) { return true }
        }
        let moyens: Set = ["carte", "cb", "especes", "cheque", "cheques", "titres", "virement"]
        let payes = lignes.filter { !$0.contains("total") && !moyens.isDisjoint(with: $0.mots) }.compactMap { Self.sommes($0).last }
        return payes.count > 1 && payes.reduce(.zero, +) == total
    }

    private static func tva(_ lignes: [String]) -> Montant? {
        var taxes: [Montant] = []
        for (i, ligne) in lignes.enumerated() where parleDeTaxe(ligne) {
            // La somme est sur la ligne, ou juste dessous, sans un mot à côté.
            var lue = taxe(sommes(ligne))
            if lue == nil, i + 1 < lignes.count, lignes[i + 1].mots.allSatisfy({ !$0.contains(where: \.isLetter) || $0.hasPrefix("eur") }) {
                lue = taxe(sommes(lignes[i + 1]))
            }
            guard let lue else { continue }
            if ligne.contains("total tva") { return lue }
            taxes.append(lue)
        }
        return taxes.isEmpty ? nil : taxes.reduce(.zero, +)
    }

    /// « N° TVA FR12… » est un numéro, « TVA comprise » parle du total, « TVA non applicable » dit qu'il n'y en a pas.
    private static func parleDeTaxe(_ ligne: String) -> Bool {
        let mots = ligne.mots
        return mots.contains("tva") && !["intracom", "compris", "inclus", "non applicable", "exoner", "liquidation"].contains(where: { ligne.contains($0) })
            && !mots.contains { $0 == "fr" || ($0.hasPrefix("fr") && $0.contains(where: \.isNumber)) }
    }

    /// La taxe parmi les sommes d'une ligne : celle qui, ajoutée au hors taxe, fait le total. Sinon la plus petite.
    private static func taxe(_ sommes: [Montant]) -> Montant? {
        sommes.first { t in sommes.contains { base in base > t && sommes.contains(base + t) } } ?? sommes.min()
    }

    /// Toutes les sommes d'une ligne : « 1 240,00 € », « 12.50 », « 45 € ». Un pourcentage ou une date n'en est pas une.
    static func sommes(_ ligne: String) -> [Montant] {
        let c = Array(ligne)
        var trouvees: [Montant] = [], i = 0
        let chiffre = { (k: Int) in k >= 0 && k < c.count && ("0"..."9").contains(c[k]) }
        let colle: Set<Character> = [".", ",", "/", "-", ":"]
        while i < c.count {
            guard chiffre(i) else { i += 1; continue }
            var fin = i
            while chiffre(fin) { fin += 1 }
            let debut = i
            i = fin
            // Un nombre collé à un autre par un point ou une barre : une date, une heure, un numéro.
            if debut > 0, colle.contains(c[debut - 1]), chiffre(debut - 2) { continue }
            var texte = String(c[debut..<fin])
            if texte.count <= 3 {
                while fin < c.count, c[fin].isWhitespace || c[fin] == ".", chiffre(fin + 1), chiffre(fin + 2), chiffre(fin + 3), !chiffre(fin + 4) {
                    texte += String(c[fin + 1...fin + 3])
                    fin += 4
                }
            }
            var centimes: String?
            if fin < c.count, c[fin] == "," || c[fin] == ".", chiffre(fin + 1), chiffre(fin + 2), !chiffre(fin + 3) {
                let apres = fin + 3
                if !(apres < c.count && colle.contains(c[apres]) && chiffre(apres + 1)) {
                    centimes = String(c[fin + 1...fin + 2])
                    fin = apres
                }
            }
            var suite = fin
            while suite < c.count, c[suite].isWhitespace { suite += 1 }
            let reste = String(c[min(suite, c.count)...])
            if reste.hasPrefix("%") { i = max(i, fin); continue }
            let euros = reste.hasPrefix("€") || reste.hasPrefix("eur")
            guard centimes != nil || euros, let e = Int(texte), let ct = Int(centimes ?? "00") else { continue }
            trouvees.append(Montant(centimes: e * 100 + ct))
            i = max(i, fin)
        }
        return trouvees
    }

    // MARK: Le numéro et le fournisseur

    private static func numero(_ lignes: [String]) -> String? {
        for ligne in lignes {
            let plate = ligne.simplifie
            guard plate.contains("facture") || plate.contains("ticket n") || plate.contains("numero"),
                  !["siret", "siren", "tva", "tel", "client"].contains(where: { plate.mots.contains($0) }) else { continue }
            let mots = ligne.split { $0.isWhitespace || "°º#:".contains($0) }
            // Un numéro contient un chiffre, et n'est ni une date ni une somme.
            if let n = mots.first(where: { m in
                m.count >= 3 && m.contains(where: \.isNumber) && !m.contains("/") && !m.contains(",") && !m.contains("€")
            }) { return String(n) }
        }
        return nil
    }

    private static func fournisseur(_ lignes: [String], connus: [String]) -> String? {
        // Un fournisseur attendu, si tous les mots de son nom sont sur le papier. En haut d'abord : c'est là qu'il s'écrit.
        let noms = lignes.map(sansAdresse), enHaut = Set(noms.prefix(4).joined()), presents = Set(noms.joined())
        // « Total », « Point P » : ces mots-là s'écrivent sur toutes les factures. Un tel nom ne se reconnaît que tout en haut, au début de sa ligne.
        let partout: Set = ["total", "carte", "facture", "client", "prix", "date", "service", "services", "paiement", "montant", "banque", "point"]
        let titres = lignes.prefix(2).filter { !$0.contains(where: \.isNumber) }.map(\.mots)
        var hauts: [String] = [], ailleurs: [String] = []
        for nom in connus {
            var mots = Regroupement.clef(nom).split(separator: " ").map(String.init)
            // « SCI des Lilas » garde sa forme : la « Banque des Lilas » est une autre maison.
            if let premier = mots.first, articles.contains(premier) { mots = nom.mots }
            let forts = mots.filter { $0.count > 2 }
            if forts.isEmpty { continue }
            if forts.allSatisfy(partout.contains) {
                if titres.contains(where: { $0.starts(with: mots) }) { hauts.append(nom) }
            } else if forts.allSatisfy(enHaut.contains) {
                hauts.append(nom)
            } else if forts.allSatisfy(presents.contains) {
                ailleurs.append(nom)
            }
        }
        if let meilleur = (hauts.isEmpty ? ailleurs : hauts).max(by: { $0.count < $1.count }) { return meilleur }
        // Sinon la première ligne qui ressemble à un nom.
        let entetes = ["facture", "ticket", "carte", "bancaire", "devis", "date", "releve", "duplicata", "bienvenue", "merci", "client"]
        return lignes.first { ligne in
            let mots = ligne.mots
            return ligne.filter(\.isLetter).count >= 3 && !ligne.contains(where: \.isNumber) && !mots.contains(where: entetes.contains)
        }.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    }

    private static let articles: Set = ["de", "du", "des", "d"]
    private static let voies: Set = [
        "rue", "r", "avenue", "av", "ave", "boulevard", "bd", "bld", "blvd", "quai", "place", "pl", "chemin", "che", "allee", "allees", "all", "impasse", "imp", "route", "rte",
        "cours", "square", "sq", "passage", "faubourg", "fbg", "fg", "esplanade", "promenade", "sentier", "villa", "cite", "hameau", "parvis", "rond", "voie", "ruelle", "residence", "galerie",
    ]

    /// Les mots d'une ligne, jusqu'à son adresse : « 14 rue des Lilas » ne parle pas de la SCI des Lilas.
    static func sansAdresse(_ ligne: String) -> [String] {
        let mots = ligne.mots, bis: Set = ["bis", "ter", "quater", "a", "b", "c", "d"]
        // Après l'un d'eux, cinq chiffres sont un numéro, pas un code postal.
        let numeros: Set = ["facture", "n", "no", "numero", "num", "ticket", "commande", "client", "ref", "reference", "bl", "devis", "piece"]
        let fin = mots.indices.dropLast().first { i in
            let mot = mots[i], suite = mots[i + 1], chiffres = mot.prefix(while: \.isNumber).count, reste = String(mot.dropFirst(chiffres))
            if ["za", "zi", "zac"].contains(mot) { return articles.contains(suite) || ["la", "le", "les", "l"].contains(suite) }
            if chiffres == 5, reste.isEmpty { return !mot.hasPrefix("00") && !suite.contains(where: \.isNumber) && (i == 0 || !numeros.contains(mots[i - 1])) }
            guard (1...4).contains(chiffres), reste.isEmpty || bis.contains(reste) else { return false }
            return voies.contains(suite) || (bis.contains(suite) && i + 2 < mots.count && voies.contains(mots[i + 2]))
        }
        return Array(mots[..<(fin ?? mots.endIndex)])
    }
}

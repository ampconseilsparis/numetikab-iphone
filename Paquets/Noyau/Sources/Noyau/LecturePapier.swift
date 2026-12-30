/// Ce que le téléphone a compris d'un papier. L'agent du cabinet relit toujours l'original : ceci sert à répondre tout de suite.
public struct Lecture: Codable, Hashable, Sendable {
    public var nature: Nature
    public var fournisseur: String?
    public var jour: Jour?
    public var montant: Montant?
    public var tva: Montant?
    public var numero: String?

    public init(nature: Nature, fournisseur: String? = nil, jour: Jour? = nil, montant: Montant? = nil, tva: Montant? = nil, numero: String? = nil) {
        self.nature = nature
        self.fournisseur = fournisseur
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
}

extension Lecture {
    /// Comprend un papier à partir de ses lignes, de haut en bas. `connus` : les fournisseurs attendus.
    public init(lignes: [String], connus: [String] = []) {
        // Les vieilles caisses écrivent encore T.V.A. et T.T.C.
        let plates = lignes.map { $0.simplifie.replacing("t.v.a", with: "tva").replacing("t.t.c", with: "ttc") }
        let tout = plates.joined(separator: "\n")
        let dit = { (mots: [String]) in mots.contains { tout.contains($0) } }

        tva = Self.tva(plates)
        numero = Self.numero(lignes)
        jour = lignes.lazy.compactMap { Jour(lu: $0) }.first
        montant = Self.total(plates)
        fournisseur = Self.fournisseur(lignes, connus: connus)

        nature = if dit(["releve de compte", "releve bancaire", "releve de votre compte", "extrait de compte", "extrait de votre compte"]) {
            .releve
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
    }

    // MARK: Le montant

    private static func total(_ lignes: [String]) -> Montant? {
        let sources = [["total ttc", "net a payer", "montant ttc", "total a payer", "ttc"], ["total"], ["montant", "a payer"]]
        for (rang, mots) in sources.enumerated() {
            for (i, ligne) in lignes.enumerated().reversed() where mots.contains(where: { ligne.contains($0) }) {
                if rang > 0, ["ht", "hors", "tva", "sous"].contains(where: { ligne.mots.contains($0) }) { continue }
                // Le montant est au bout de la ligne, ou juste dessous.
                if let m = sommes(ligne).last ?? (i + 1 < lignes.count ? sommes(lignes[i + 1]).first : nil) { return m }
            }
        }
        return lignes.flatMap(sommes).max()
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
        let presents = Set(lignes.flatMap(\.mots))
        // Un fournisseur attendu, si tous les mots de son nom sont sur le papier.
        let reconnus = connus.filter { nom in
            let mots = Regroupement.clef(nom).split(separator: " ").map(String.init).filter { $0.count > 2 }
            return !mots.isEmpty && mots.allSatisfy(presents.contains)
        }
        if let meilleur = reconnus.max(by: { $0.count < $1.count }) { return meilleur }
        // Sinon la première ligne qui ressemble à un nom.
        let entetes = ["facture", "ticket", "carte", "bancaire", "devis", "date", "releve", "duplicata", "bienvenue", "merci", "client"]
        return lignes.first { ligne in
            let mots = ligne.mots
            return ligne.filter(\.isLetter).count >= 3 && !ligne.contains(where: \.isNumber) && !mots.contains(where: entetes.contains)
        }.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    }
}

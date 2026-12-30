// Ce que dit le robot dans Argent, dans Équipe, et quand on vous demande un papier.
extension Paroles {
    public static func aVous(_ a: Argent, _ aujourdhui: Jour) -> Parole {
        let m = a.aVous(aujourdhui)
        guard m > .zero else { return Parole(t("Attention, tout votre compte est déjà promis."), .desole) }
        // Ce qui va partir est en partie estimé : ce qui reste l'est aussi.
        if a.sansTva == true { return Parole(t("Environ \(m.rond) sont à vous, moins la TVA à payer."), .somme(m.arrondi)) }
        return Parole(t("Sur votre compte, environ \(m.rond) sont à vous."), .somme(m.arrondi))
    }
    public static let argentVide = Parole(t("Votre compte arrive bientôt ici."), .page)

    /// Oui, ou combien il manquerait et quand.
    public static func idee(_ p: Prevision) -> Parole {
        let (rang, bas) = p.auPlusBas
        // Sans ses ventes habituelles, on ne promet rien : on dit seulement ce que ça laisse.
        guard p.avecVentes else {
            let m = Montant(centimes: abs(bas.centimes))
            return Parole(t("Sans compter vos ventes, il \(bas.centimes < 0 ? "manquerait" : "resterait") \(m.rond)."), .somme(m.arrondi))
        }
        guard bas.centimes >= 0 else {
            let manque = Montant(centimes: -bas.centimes)
            return Parole(t("Il manquerait \(manque.rond) le \(p.jour(rang).long)."), .somme(manque.arrondi))
        }
        guard bas.centimes >= 200_000 else { return Parole(t("Oui, mais ce serait juste : \(bas.rond) au plus bas."), .somme(bas.arrondi)) }
        return Parole(t(p.avecTVA ? "Oui, vous pouvez." : "Oui, si vous gardez de quoi payer la TVA."), .content)
    }
    public static func leMois(_ b: BilanDuMois) -> Parole {
        guard let reste = b.parts.first(where: { $0.reste == true }) else { return Parole(t("Voilà où est allé votre argent.")) }
        return Parole(t("Sur 100 € de ventes, \(reste.vous) € sont pour vous."), .somme(Montant(euros: reste.vous)))
    }
    public static let nouvelleFacture = Parole(t("C’est pour qui, et pour combien ?"), .yeux(.bas))
    public static func facturePrete(_ m: Montant, _ c: String) -> Parole { Parole(t("C’est bien ça ? \(c) la fera."), .somme(m)) }
    public static func factureDemandee(_ c: String) -> Parole { Parole(t("\(c) la prépare et vous prévient ici."), .mail) }
    public static func relance(_ client: String) -> Parole { Parole(t("C’est parti chez \(client)."), .mail) }
    public static func avances(_ m: Montant) -> Parole {
        m > .zero ? Parole(t("La société vous doit \(m.complet)."), .somme(m)) : Parole(t("Vous avez payé pour la société ? Dites-moi."))
    }
    public static let rembourse = Parole(t("C’est noté. Faites-vous le virement."), .content)

    // MARK: L'équipe

    public static func equipe(_ e: Equipe) -> Parole {
        let mois = Jour.nom(duMois: e.mois)
        if e.envoyees != nil { return Parole(t("Les heures de \(mois) sont parties. Merci !"), .content) }
        let change = e.salaries.contains { $0.ecart != nil || !$0.absences.isEmpty }
        return Parole(t(change ? "C’est noté. J’envoie les heures ?" : "En \(mois), tout le monde a fait ses heures ?"), .yeux(.bas))
    }
    public static let equipeVide = Parole(t("Votre équipe arrive bientôt ici."), .page)
    public static func salarie(_ s: Salarie) -> Parole { Parole(t("Qu’est-ce qui change pour \(s.prenom) ?"), .yeux(.bas)) }
    public static let bulletins = Parole(t("Touchez un nom pour lui envoyer son bulletin."), .page)
    public static let heuresParties = Parole(t("C’est parti. Les bulletins suivent."), .mail)
    public static func embauche(_ net: Int) -> Parole {
        let cout = Montant(euros: Idee.cout(net: net))
        return Parole(t("Ça coûte environ \(cout.rond) par mois."), .somme(cout.arrondi))
    }
    public static func embaucheEnvoyee(_ c: String) -> Parole { Parole(t("\(c) s’occupe de tout."), .content) }

    // MARK: On vous demande un papier

    public static func lot(_ l: Lot) -> Parole {
        l.pretes == l.pieces.count ? Parole(t("Tout est prêt, à envoyer d’un coup."), .content)
            : Parole(t(l.pretes > 1 ? "\(l.pretes) papiers sur \(l.pieces.count) sont déjà prêts." : "\(l.pretes) papier sur \(l.pieces.count) est déjà prêt."), .calcul("\(l.pretes)/\(l.pieces.count)"))
    }
    public static func papierDemande(_ c: String) -> Parole { Parole(t("C’est demandé à \(c)."), .mail) }
    public static let ouvreLettre = Parole(t("Je l’ouvre…"), .lire)
    public static let lisez = Parole(t("Lisez-la en entier. Vous signerez à la fin."), .lire)
    public static let toutVu = Parole(t("Vous avez tout lu. Vous pouvez signer."), .content)
    public static let pasTout = Parole(t("Il reste une page à voir."), .lire)
    public static let lettreFermee = Parole(t("Elle ne s’ouvre pas. On réessaie ?"), .desole)
    public static let signez = Parole(t("Signez avec le doigt, dans le cadre."), .yeux(.bas))
    public static let signe = Parole(t("C’est signé, merci."), .content)
}

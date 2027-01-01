/// Ce que dit le robot, et la tête qu'il fait. Une phrase par situation : c'est elle qui explique l'écran.
public enum Paroles {
    // MARK: Entrer

    public static let bienvenue = Parole(t("Bonjour ! À quelle adresse je vous écris ?"))
    public static let codeParti = Parole(t("Je vous ai écrit. Le code est dans vos mails."), .mail)
    public static func codeFaux(reste: Int) -> Parole {
        Parole(t(reste > 1 ? "Ce n’est pas ce code. Encore \(reste) essais." : "Ce n’est pas ce code. Encore un essai."), .desole)
    }
    public static let sansCode = Parole(t("Mettez d’abord un code à votre iPhone, dans Réglages."), .desole)
    public static let codePerime = Parole(t("Ce code est trop vieux. J’en envoie un autre ?"), .desole)
    public static let essaisFinis = Parole(t("Trop d’essais. Attendez dix minutes, puis redemandez un code."), .desole)
    public static let cEstVous = Parole(t("C’est bien vous ?"), .yeux(.papier))
    public static func entre(_ prenom: String) -> Parole { Parole(t("Bienvenue \(prenom) !"), .content) }
    public static func ferme() -> Parole { Parole(t("Votre accès est fermé."), .desole) }
    public static let miseAJour = Parole(t("Il y a une nouvelle version."), .yeux(.bas))

    // MARK: Factures

    public static func mois(_ m: MoisEnCours, prenom: String) -> Parole {
        if m.queDesDocuments { return Parole(t("Plus \(m.reste > 1 ? "que \(m.reste) documents" : "qu’un document"), et tout y est !")) }
        // Un Kbis n'est pas un papier de décembre, ni le relevé de novembre qu'on attend encore.
        let pour = m.queDuMois ? " pour \(Jour.nom(duMois: m.mois))" : ""
        return switch m.reste {
        case 2...: Parole(t("Il me manque \(m.reste) papiers\(pour)."))
        case 1: Parole(t(m.documents.isEmpty ? "Plus qu’un papier\(pour) !" : "Il me manque un document."))
        case _ where m.enRoute > 0: toutPris
        case _ where m.questionOuverte: Parole(t("Plus qu’une question."), .yeux(.bas))
        // Rien n'est encore compté : on ne promet pas que tout y est.
        default: m.attendus == 0 ? vide(prenom) : Parole(t("Tout y est. Merci \(prenom) !"), .content)
        }
    }

    /// Plus rien à prendre, mais tout n'est pas encore arrivé au cabinet.
    public static let toutPris = Parole(t("Tout est pris. Je l’envoie dès que je peux."), .content)

    public static func fournisseur(_ f: Fournisseur) -> Parole {
        let n = f.manquants.count
        if n == 0, f.enRoute > 0 { return toutPris }
        if f.nature == .document { return n > 0 ? Parole(t("Il me manque ce document.")) : f.paiements.contains(where: \.estRecu) ? documentRecu : merci }
        if f.nature.duMois {
            let z = f.nature == .ticketZ, nom = z ? "ticket Z" : "relevé"
            if n == 0 { return Parole(t("Votre \(nom) est là."), .content) }
            return Parole(t(n > 1 ? "Il me manque \(n) \(z ? "tickets Z" : "relevés")."
                : "Il me manque votre \(nom)\(f.manquants.first?.jour.map { " " + Textes.Factures.de($0.mois) } ?? "")."))
        }
        return switch n {
        case 2...: Parole(t("Il en manque \(n) chez \(f.nom)."))
        case 1: Parole(t(f.nature.estFeminin ? "Il n’en manque qu’une." : "Il n’en manque qu’un."))
        default: Parole(t("\(f.nom), tout est là."), .content)
        }
    }

    /// Un Kbis, une attestation : il n'y a pas de paiement à retrouver.
    public static let documentRecu = Parole(t("C’est bien reçu, merci."), .content)

    public static let toutEstIci = Parole(t("Tout ce que j’ai reçu est ici."), .content)
    public static func sansVous(_ n: Int, mois: Int, encore: Int, aPrendre: Int) -> Parole {
        encore < aPrendre ? Parole(t("Vous n’en aurez plus que \(encore) par mois."), .calcul(String(encore)))
            : Parole(t("En \(Jour.nom(duMois: mois)), \(n > 1 ? "\(n) papiers sont venus tout seuls" : "\(n) papier est venu tout seul")."), .calcul(String(n)))
    }
    public static let rappel = Parole(t("Une fois par semaine, pas plus."))
    public static func rappelGarde(_ r: Rappel) -> Parole { Parole(t(r == .jamais ? "D’accord, je ne dirai rien." : "C’est noté, une seule fois."), .content) }
    public static let autrement = Parole(t("Comme vous voulez. Tout arrive au même endroit."), .yeux(Regard(0, 3)))
    public static let merci = Parole(t("C’est noté, merci."), .content)

    public static func vide(_ prenom: String) -> Parole { Parole(t("Bonjour \(prenom) ! Rien ne presse."), .content) }
    public static let ouvre = Parole(t("J’ouvre vos comptes…"), .page)
    public static func sansReseau(_ enAttente: Int) -> Parole {
        Parole(t(enAttente > 0 ? "Pas de réseau. J’envoie dès qu’il revient." : "Pas de réseau. Vos photos partiront plus tard."), .desole)
    }
    public static let panne = Parole(t("Le cabinet ne répond pas. Je réessaie."), .desole)
    /// Une question, une recherche : elle ne se garde pas, le client la refait.
    public static let pasParti = Parole(t("Ça n’est pas parti. Réessayez dans un moment."), .desole)
    /// Des papiers pris, mais pas encore arrivés.
    public static func garde(_ n: Int, reseau: Bool) -> Parole {
        guard reseau else { return Parole(t(n > 1 ? "Pas de réseau. Je les garde, ils partiront tout seuls." : "Pas de réseau. Je le garde, il partira tout seul."), .content) }
        return Parole(t(n > 1 ? "Le cabinet ne répond pas. Je les garde, et je réessaie." : "Le cabinet ne répond pas. Je le garde, et je réessaie."), .content)
    }

    // MARK: Je ne l'ai pas

    public static let pasGrave = Parole(t("Pas grave, dites-moi."))
    public static let cherche = Parole(t("Je cherche…"), .lire)
    public static func trouve(_ n: Nature) -> Parole { Parole(t("\(n.estFeminin ? "La" : "Le") voilà, je l’avais déjà !"), .content) }
    public static func pasTrouve(_ n: Nature, _ collaborateur: String) -> Parole {
        Parole(t("Je ne \(n.estFeminin ? "la" : "le") trouve pas. Je cherche encore, et je vous dis."), .desole)
    }
    public static let mailPret = Parole(t("Le mail est prêt."), .mail)

    // MARK: Prendre en photo

    public enum Viseur: Hashable, Sendable { case vise, net, lit }

    public static func viseur(_ v: Viseur, nature: Nature) -> Parole {
        switch v {
        case .vise: Parole(t(nature.estFeminin ? "Posez-la bien à plat." : "Posez-le bien à plat."), .yeux(.papier))
        case .net: Parole(t("C’est net, allez-y !"), .yeux(.papier))
        case .lit: Parole(t("Je lis…"), .calcul())
        }
    }

    /// L'anneau se remplit : la photo part toute seule.
    public static func jePrends(_ n: Nature) -> Parole { Parole(t(n.estFeminin ? "Ne bougez plus, je la prends." : "Ne bougez plus, je le prends."), .yeux(.papier)) }

    // MARK: Plusieurs photos avant d'envoyer

    /// Un papier de plusieurs pages : laquelle montrer, et s'il en manque une.
    public static func pages(_ reste: Reste, prises n: Int, lit: Bool, floue: Bool) -> Parole {
        if floue { return Parole(t("Cette page est floue. Reprenez-la."), .desole) }
        if lit { return Parole(t("Je lis la page \(n)…"), .lire) }
        return switch reste {
        case .page(let k, let sur): Parole(t(k == n + 1 ? "Page \(n) sur \(sur), c’est bon. Montrez-moi la page \(k)." : "Il me manque la page \(k)."), .yeux(.papier))
        case .autre: Parole(t("Il y a une suite. Montrez-moi la page suivante."), .yeux(.papier))
        case .total: Parole(t("Je ne vois pas le total. Il y a une autre page ?"), .yeux(.papier))
        case .rien: Parole(t("Page \(n), c’est bon. Une autre page ?"), .yeux(.papier))
        case .complet: Parole(t("Les \(lettres(n)) pages sont là."), .content)
        }
    }

    /// Il a touché « Page 2 », ou « Autre facture » : rien n'est encore pris.
    public static func montrez(page: Int?) -> Parole { Parole(t(page.map { "Montrez-moi la page \($0)." } ?? "Montrez-moi l’autre facture."), .yeux(.papier)) }

    /// « Trois pages, une seule facture. »
    public static func reunies(_ n: Int, _ nature: Nature) -> Parole {
        Parole(t("\(lettres(n).majuscule) pages, \(nature.estFeminin ? "une seule" : "un seul") \(Textes.Factures.nom(nature).minuscule)."), .content)
    }

    /// Des papiers à la suite. Il dit le nom et le montant du dernier : le client voit que c'est bien lu, sans s'arrêter.
    public static func rafale(_ dernier: Lecture?, nature: Nature, floue: Bool) -> Parole {
        if floue { return Parole(t(nature.estFeminin ? "Celle-là est floue. Reprenez-la." : "Celui-là est flou. Reprenez-le."), .desole) }
        guard let l = dernier else { return Parole(t("Je lis. Continuez."), .lire) }
        if l.nature == .ticketCarte { return ticketCarte }
        let visage = l.montant.map(Visage.somme) ?? .content
        if l.nature.duMois, let jour = l.jour { return Parole(t("\(Textes.Envoi.quoi(l.nature, l.debut, jour)), c’est pris."), visage) }
        guard let nom = l.fournisseur else { return Parole(t(nature.estFeminin ? "C’est pris. La suivante ?" : "C’est pris. Le suivant ?"), visage) }
        return Parole(t(l.montant.map { "\(nom), \($0.complet)." } ?? "\(nom), c’est pris."), visage)
    }
    /// Plusieurs papiers côte à côte dans le viseur.
    public static func vois(_ n: Int, seul: Bool = false) -> Parole { Parole(t(seul ? "J’en vois \(n). Ne bougez plus." : "J’en vois \(n), allez-y !"), .yeux(Regard(4, 4))) }

    /// Des photos prises, et pas encore envoyées.
    public static func enMain(_ n: Int) -> Parole {
        Parole(t(n > 1 ? "Elles ne sont pas encore parties. Je les envoie ?" : "Elle n’est pas encore partie. Je l’envoie ?"), .yeux(.bas))
    }
    public static func jeLesGarde(_ n: Int) -> Parole { Parole(t(n > 1 ? "Je vous les garde pour tout à l’heure." : "Je vous la garde pour tout à l’heure."), .content) }
    public static let efface = Parole(t("C’est effacé."))

    public static func lus(_ papiers: [Papier]) -> Parole {
        guard let p = papiers.first else { return merci }
        if p.nature == .document { return documentRecu }
        if papiers.count > 1 {
            let rapproches = papiers.allSatisfy { $0.etape == .rapprochee }
            return Parole(t(rapproches ? "\(papiers.count) papiers, \(papiers.count) paiements retrouvés." : "\(papiers.count) papiers lus d’un coup."), .content)
        }
        if p.nature == .releve { return Parole(t("C’est bien celui \(Textes.Factures.de(p.mois.mois))."), .content) }
        if p.nature == .ticketZ {
            return Parole(t(p.couvreUnMois ? "Vos ventes \(Textes.Factures.de(p.mois.mois))." : "Vos ventes du \(p.jour.long)."), p.montant.map(Visage.somme) ?? .content)
        }
        return Parole(t("C’est bien \(p.nature.estFeminin ? "celle" : "celui") du \(p.jour.long)."), p.montant.map(Visage.somme) ?? .content)
    }

    public static func papier(_ p: Papier) -> Parole {
        if let dit = p.dit { return dit }
        if Textes.Envoi.estReconnu(p) { return documentRecu }
        guard p.etape == .rapprochee else { return Parole(t("Je m’en occupe. Vous n’avez rien à faire."), .content) }
        return Parole(t(p.nature.estFeminin ? "Elle est dans vos comptes." : "Il est dans vos comptes."), .content)
    }

    public static func laquelle(_ n: Int, _ nature: Nature) -> Parole {
        Parole(t(n == 1 || nature.duMois ? "Je ne suis pas sûr. C’est \(n == 1 ? "bien ça" : "lequel") ?" : n == 2 ? "Deux paiements se ressemblent." : "Plusieurs paiements se ressemblent."), .yeux(.bas))
    }
    public static let inconnu = Parole(t("Je ne le vois pas dans la liste."), .yeux(.bas))
    /// « C'est celui de novembre. Il me faut décembre. »
    public static func autreMois(lu: Jour?, voulu: Jour?) -> Parole {
        guard let lu, let voulu else { return inconnu }
        let annee = lu.annee == voulu.annee ? "" : " \(lu.annee)"
        return Parole(t("C’est celui \(Textes.Factures.de(lu.mois))\(annee). Il me faut \(Jour.nom(duMois: voulu.mois))."), .yeux(.bas))
    }
    /// Le ticket Z d'un soir, un relevé de quinzaine.
    public static func partiel(_ l: Lecture) -> Parole {
        guard let fin = l.jour else { return inconnu }
        let debut = l.debut ?? fin, dit = debut == fin ? "C’est celui du \(fin.long)." : debut.jour > 5 ? "Il commence le \(debut.long)." : "Il s’arrête au \(fin.long)."
        return Parole(t(dit + " Il me faut tout le mois."), .yeux(.bas))
    }
    public static let dejaRecue = Parole(t("Je l’ai déjà, merci !"), .content)
    public static func refuse(_ r: Envoi.Refus) -> Parole {
        Parole(t(r == .illisible ? "Celle-ci, je n’arrive pas à la lire." : "Ce fichier ne passe pas."), .desole)
    }
    /// Plusieurs papiers d'un coup, et certains sont à refaire.
    public static func presque(_ n: Int) -> Parole { Parole(t(n > 1 ? "J’en ai pris \(n). Il en reste à refaire." : "J’en ai pris un. Il en reste à refaire."), .yeux(.bas)) }
    /// Pris tout seul, et ce n'est pas un achat.
    public static let pasUnPapier = Parole(t("Je ne connais pas ce papier. Appuyez pour l’envoyer."), .yeux(.bas))
    public static let camera = Parole(t("Je ne vois rien, l’appareil photo est coupé."), .desole)
    public static let adresseCopiee = Parole(t("L’adresse est copiée. Donnez-la aussi à vos fournisseurs."), .mail)

    // MARK: Le ticket de carte

    public static let ticketCarte = Parole(t("C’est le ticket de carte. Il me faut la facture."), .desole)
    public static let mefiance = Parole(t("Je peux le prendre, mais attention."), .yeux(.bas))
    public static func pris(_ collaborateur: String) -> Parole { Parole(t("D’accord, je le prends."), .content) }
    public static let bonne = Parole(t("C’est la bonne, merci."), .content)
    /// Une facture de l'année sur plusieurs : on continue.
    public static func encore(_ n: Int) -> Parole { Parole(t(n > 1 ? "Merci ! Encore \(n), et c’est complet." : "Merci ! Encore une, et c’est complet."), .calcul(String(n))) }

    // MARK: Le bilan

    /// `seul` : les réponses des fournisseurs arrivent au cabinet sans passer par le client.
    public static func bilan(_ b: BilanEnCours, collaborateur c: String, aujourdhui: Jour, seul: Bool = true) -> Parole {
        if b.fini {
            guard b.termine(aujourdhui) else { return Parole(t("Tout y est, jusqu’à aujourd’hui."), .content) }
            return Parole(t(b.gestes.contains { $0.etat == .force } ? "C’est complet. \(c) fait votre bilan." : "Tout y est. \(c) fait votre bilan."), .content)
        }
        let n = b.aFaire.count
        if n == 0 {
            guard !b.demandes.isEmpty else { return Parole(t("Il ne manque que des petits tickets."), .yeux(.bas)) }
            let attend = !seul && b.gestes.contains { $0.etat == .demande }
            return Parole(t(attend ? "Tout est demandé. Envoyez-moi leurs réponses." : "Tout est demandé. La suite arrive sans vous."), .content)
        }
        // Il ne reste que le stock et la caisse : ce ne sont pas des factures.
        guard b.facturesManquantes > 0 else { return Parole(t("Il me faut encore deux chiffres."), .yeux(.bas)) }
        let manquent = Visage.calcul(String(b.facturesManquantes))
        if n == b.gestes.count {
            return Parole(t("\(Textes.nombre(b.facturesManquantes, "facture", "factures")) à retrouver en \(lettres(n)) geste\(n > 1 ? "s" : "")."), manquent)
        }
        return Parole(t(n == 1 ? "Plus qu’un geste." : "Plus que \(lettres(n)) gestes."), manquent)
    }

    public static func geste(_ g: Geste) -> Parole {
        switch g.etat {
        case .recu: return Parole(t("\(g.nom), tout est là."), .content)
        case .attend: return toutPris
        case .demande: return Parole(t("On attend la réponse."), .mail)
        case .lecture: return Parole(t("On range vos factures, une par une."), .lire)
        case .force:
            let dit = switch g.piece {
            case .factures: "Vous les avez retrouvées ? Je les prends."
            case .facture: "Vous l’avez retrouvée ? Je la prends."
            default: "Vous l’avez retrouvé ? Je le prends."
            }
            return Parole(t(dit), .yeux(.bas))
        case nil: break
        }
        return switch (g.genre, g.piece) {
        case (.fichier, _) where g.manquent <= 1: Parole(t("Il n’en manque plus qu’une."), .page)
        case (.fichier, _): Parole(t(g.unParUn ? "Montrez-les-moi, une par une." : "Voici où trouver les \(g.manquent) factures."), .page)
        case (.chiffres, _): Parole(t("Il me faut encore deux chiffres."), .yeux(.bas))
        case (.mail, .echeancier): Parole(t("L’échéancier du contrat suffit pour l’année."), .mail)
        case (.mail, .facture): Parole(t("Je lui demande un double. Relisez, envoyez."), .mail)
        default: Parole(t("Le mail est prêt. Relisez, envoyez."), .mail)
        }
    }

    public static let sansFacture = Parole(t("Je peux faire sans, mais attention."), .yeux(.bas))
    public static let anDernier = Parole(t("Je peux reprendre l’an dernier, mais attention."), .yeux(.bas))
    public static func stock(_ m: Montant?, le jour: Jour?) -> Parole {
        Parole(t("Combien valait votre stock\(jour.map { " le \($0.long) au soir" } ?? "") ?"), m.map(Visage.somme) ?? .yeux(.bas))
    }
    public static func caisse(_ m: Montant?) -> Parole { Parole(t("Et dans la caisse, combien d’espèces ?"), m.map(Visage.somme) ?? .yeux(.bas)) }
    public static func stockLu(_ m: Montant) -> Parole { Parole(t("J’ai lu \(m.rond) sur votre liste."), Visage.somme(m.arrondi)) }
    public static func demande(seul: Bool) -> Parole { Parole(t(seul ? "C’est parti. La réponse arrivera chez moi." : "C’est parti. Envoyez-moi sa réponse."), .mail) }
    /// Il réclame un remboursement : la réponse est pour lui, pas pour nous.
    public static let reclame = Parole(t("C’est parti. Dites-moi s’il refuse."), .mail)
    public static func aRepondu(_ destinataire: String) -> Parole { Parole(t("\(destinataire) a répondu."), .content) }
    /// Toutes les factures de son fichier sont rangées.
    public static func toutRange(_ g: Geste) -> Parole { Parole(t("\(g.nom), tout est là."), .content) }
    public static func continueSans(_ collaborateur: String) -> Parole { Parole(t("D’accord, on continue sans."), .content) }

    public static let stockManque = Parole(t("Il me faut votre stock, même à peu près."), .yeux(.bas))
    public static let caisseManque = Parole(t("Et les espèces de la caisse ?"), .yeux(.bas))
    public static let jeLis = Parole(t("Parfait, je le lis."), .lire)

    /// Son fichier part, puis il arrive. Personne ne l'a encore lu : on n'annonce aucun compte.
    public static let jePrendsLeFichier = Parole(t("Je prends votre fichier."), .lire)
    public static let fichierArrive = Parole(t("C’est arrivé. On range les factures une par une."), .content)

    public static let litTout = Parole(t("Je les lis toutes."), .lire)
    public static func toutLu(_ n: Int) -> Parole { Parole(t(n > 1 ? "Vos \(n) factures y sont toutes." : "Votre facture y est."), .content) }
    public static func dUnCoup(_ n: Int) -> Parole { Parole(t("\(n) d’un coup, bravo !"), .content) }

    // MARK: Documents

    public static let prets = Parole(t("Vos papiers sont ici, prêts à envoyer."), .content)
    public static let rayon = Parole(t("Touchez un papier pour le lire."), .page)
    public static let ouvreOriginal = Parole(t("Je l’ouvre…"), .lire)
    public static let originalFerme = Parole(t("Il ne s’ouvre pas. On réessaie ?"), .desole)
    public static let sansOriginal = Parole(t("Je n’ai pas l’original ici."), .yeux(.bas))
    public static let original = Parole(t("Voilà l’original."), .page)
    public static func documentsVides(_ c: String) -> Parole { Parole(t("Je prépare vos papiers."), .page) }
    public static let reserve = Parole(t("Ici, vous envoyez les factures."), .yeux(.bas))

    // MARK: Questions

    public static func questions(_ collaborateur: String) -> Parole { Parole(t("Demandez-moi. \(collaborateur) relit chaque réponse."), .content) }
    public static func regarde(_ collaborateur: String) -> Parole { Parole(t("Je prépare la réponse. \(collaborateur) la relit."), .lire) }
    public static let trouveReponse = Parole(t("J’ai trouvé."), .content)

    /// Un message du cabinet, l'application ouverte. Pour ce qui manque, la liste le dit déjà.
    public static func arrive(_ s: Avis.Sorte) -> Parole? {
        switch s {
        case .manque, .mois: nil
        case .reponse: Parole(t("Votre réponse est là."), .mail)
        case .question: Parole(t("J’ai une question pour vous."))
        case .reprendre: Parole(t("Une photo est à reprendre."), .desole)
        case .tva: Parole(t("Votre TVA part demain."), .mail)
        }
    }
    public static func repondra(_ collaborateur: String) -> Parole { Parole(t("\(collaborateur) vous répondra ici."), .mail) }
    /// Le cabinet n'a pas voulu d'une réponse : elle revient dans la liste.
    public static func pasPris(_ collaborateur: String) -> Parole { Parole(t("Je n’ai pas pu le noter. Dites-le à \(collaborateur)."), .desole) }

    // MARK: Votre espace

    public static func compte(_ prenom: String) -> Parole { Parole(t("Ici, c’est vous qui décidez.")) }
    public static let avantDeFermer = Parole(t("Vous nous quittez ?"), .desole)

    // MARK: Depuis une autre application. Rien à choisir : il prend, et le tri se fait au cabinet.

    public static func jePrends(_ n: Int) -> Parole { Parole(t(n > 1 ? "Je prends vos \(n) documents." : "Je prends votre document."), .lire) }
    public static let cestParti = Parole(t("C’est parti. Je m’occupe du tri."), .content)
    /// C'est long, un gros fichier ou peu de réseau : la fenêtre se ferme, et l'envoi se finit derrière.
    public static let jeFinis = Parole(t("C’est en route. Je finis sans vous."), .content)
    /// Personne n'est encore entré sur cet iPhone.
    public static func sansAcces(_ n: Int) -> Parole { Parole(t(n > 1 ? "Je garde vos \(n) documents." : "Je garde votre document."), .yeux(.bas)) }
    /// Rien ne peut partir de cette fenêtre.
    public static let pasDIci = Parole(t("Je ne peux pas le prendre d’ici."), .desole)
    /// Certains ne passent pas. Les autres sont pris.
    public static func sauf(_ laisses: Int, pris: Int) -> Parole {
        guard pris > 0 else { return Parole(t(laisses > 1 ? "Ces fichiers ne passent pas." : "Ce fichier ne passe pas."), .desole) }
        let combien = pris > 1 ? "\(pris)" : "un"
        return Parole(t("J’en ai pris \(combien). " + (laisses > 1 ? "Les autres ne passent pas." : "Celui-ci ne passe pas.")), .desole)
    }

    /// L'application est ouverte, et il vient d'arriver au cabinet.
    public static let jeTrie = Parole(t("C’est arrivé. Je regarde ce que c’est."), .lire)
    /// Le tri est fait : on dit ce que c'était. Ce qui ne se reconnaît pas va chez la personne qui suit le dossier, jamais au client.
    public static func trie(_ p: Papier, _ collaborateur: String) -> Parole {
        if Textes.Envoi.estReconnu(p) { return Parole(t("\(p.fournisseur). C’est bien reçu."), .content) }
        if p.nature == .document { return Parole(t("Je ne sais pas ce que c’est. \(collaborateur) regarde."), .yeux(.bas)) }
        if p.nature.duMois { return Parole(t("Votre \(Textes.Envoi.quoi(p.nature, p.debut, p.jour).minuscule). C’est bien reçu."), .content) }
        return Parole(t("\(p.fournisseur)\(p.montant.map { ", " + $0.complet } ?? ""). C’est bien reçu."), .content)
    }

    /// « six », « deux » : à voix haute, un petit nombre se dit en lettres.
    static func lettres(_ n: Int) -> String {
        let mots = ["zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix"]
        return mots.indices.contains(n) ? mots[n] : String(n)
    }
}

extension Visage {
    /// Une somme sur l'écran du robot : sans centimes quand elle tombe juste, arrondie à l'euro quand elle ne tient pas.
    public static func somme(_ m: Montant) -> Visage {
        let choix = m.centimes.isMultiple(of: 100) ? [m.rond] : [m.complet, m.rond]
        return .calcul(choix.first { Pinceau.largeur($0) <= colonnes } ?? String(m.rond.prefix(8)))
    }
}

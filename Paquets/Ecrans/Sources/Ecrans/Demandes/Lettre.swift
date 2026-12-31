import Foundation
import Noyau
import PDFKit
import SwiftUI

/// Où en est la lecture d'un document à signer. On ne signe que ce qu'on a vu en entier.
struct Lettre: Equatable {
    var fichier: Data?
    var ratee = false
    var pages = 0
    /// Les pages dont le bas est passé à l'écran.
    var vues: Set<Int> = []

    /// Combien de pages de CE document sont vues, qu'il en ait deux ou quarante.
    var dejaVues: Int { (0..<pages).count { vues.contains($0) } }
    var lue: Bool { pages > 0 && dejaVues == pages }
}

/// Le document entier, page après page. « Signer » n'arrive qu'une fois la dernière page vue.
struct SceneSignature: View {
    @Bindable var espace: Espace
    let document: ASigner
    /// Un appui de plus sur « Lire la suite ».
    @State private var suite = 0

    private var lettre: Lettre { espace.lettres[document.id] ?? Lettre() }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
                boutons.padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 10)
            }
            .background { Color.fond.ignoresSafeArea(edges: .bottom) }
            .clipShape(FormeFeuille())
            .accessibilityHidden(espace.signe)
            if espace.signe, document.signeLe == nil {
                Rectangle().fill(Color.nuit.opacity(0.5)).ignoresSafeArea(edges: .bottom)
                    .onTapGesture { fermerLeCadre() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                signer.transition(.move(edge: .bottom))
            }
        }
        .task(id: document.id) { await espace.ouvrir(lettre: document.id) }
    }

    @ViewBuilder private var page: some View {
        if let fichier = lettre.fichier {
            PagesPDF(fichier: fichier, suite: suite, debut: lettre.vues.max() ?? 0) { espace.vues($0, de: $1, lettre: document.id) }
                .overlay(alignment: .topTrailing) {
                    if !lettre.lue, lettre.pages > 1 {
                        Text(Textes.Signature.vues(lettre.dejaVues, sur: lettre.pages))
                            .texte(13.5, .semibold, .white).monospacedDigit()
                            .dynamicTypeSize(...(.xLarge))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.marine.opacity(0.88), in: .capsule)
                            .padding(12)
                            .allowsHitTesting(false)
                    }
                }
        } else if lettre.ratee {
            Text(Textes.Signature.fermee).texte(16, .regular, .encreDouce).multilineTextAlignment(.center).padding(32)
        } else {
            ProgressView().tint(Color.marine)
        }
    }

    @ViewBuilder private var boutons: some View {
        if document.signeLe != nil {
            VStack(alignment: .leading, spacing: 10) {
                Text(Textes.Signature.gardee).texte(14, .regular, .encreDouce)
                Button(Textes.Papiers.clair) { espace.eteindre() }.buttonStyle(BoutonPrincipal())
            }
        } else if lettre.ratee {
            Button(Textes.reessayer) { Task { await espace.ouvrir(lettre: document.id) } }.buttonStyle(BoutonPrincipal())
        } else {
            CoteACote {
                Button(Textes.Envoi.uneQuestion) { espace.demander(sur: document.nom) }.buttonStyle(BoutonSecond())
                if lettre.lue {
                    Button(Textes.Signature.signer) { Task { await espace.allerSigner(document) } }.buttonStyle(BoutonPrincipal()).disabled(espace.occupe)
                } else {
                    Button(Textes.Signature.suite) { suite += 1 }.buttonStyle(BoutonPrincipal()).disabled(lettre.fichier == nil)
                }
            }
        }
    }

    private var signer: some View {
        PanneauBas(fermer: fermerLeCadre) {
            TitrePanneau(Textes.Signature.titre).padding(.bottom, 12)
            CadreSignature(trace: $espace.trace)
            Text(Textes.Signature.accord).texte(14, .regular, .encreDouce).padding(.top, 10)
        } boutons: {
            CoteACote {
                Button(Textes.Signature.recommencer) { espace.trace = [] }.buttonStyle(BoutonSecond()).disabled(espace.trace.isEmpty)
                Button(Textes.Signature.signer) { espace.signer(document) }.buttonStyle(BoutonPrincipal()).disabled(!espace.signatureTracee)
            }
        }
    }

    private func fermerLeCadre() {
        withAnimation(espace.mouvement(.glisse)) {
            espace.signe = false
            espace.trace = []
        }
    }
}

/// Les pages d'un PDF, l'une sous l'autre, ou une photo. On peut les agrandir avec deux doigts.
struct PagesPDF: UIViewRepresentable {
    let fichier: Data
    var suite = 0
    /// Où il s'était arrêté.
    var debut = 0
    var vues: @MainActor (Set<Int>, Int) -> Void = { _, _ in }

    func makeUIView(context: Context) -> LecteurPages {
        let v = LecteurPages()
        v.vues = vues
        v.debut = debut
        v.ouvrir(fichier)
        return v
    }

    func updateUIView(_ v: LecteurPages, context: Context) {
        v.vues = vues
        if v.fichier != fichier { v.ouvrir(fichier) }
        if v.suite != suite {
            v.suite = suite
            v.descendre()
        }
    }
}

final class LecteurPages: PDFView {
    var vues: @MainActor (Set<Int>, Int) -> Void = { _, _ in }
    var fichier = Data()
    var suite = 0
    var debut = 0
    private var passees: Set<Int> = []
    private var defile: NSKeyValueObservation?
    private var large: CGFloat = 0

    private var defileur: UIScrollView? { subviews.compactMap { $0 as? UIScrollView }.first }

    func ouvrir(_ f: Data) {
        fichier = f
        passees = []
        large = 0
        displayMode = .singlePageContinuous
        displayDirection = .vertical
        pageBreakMargins = UIEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
        backgroundColor = UIColor(Color.fond)
        pageShadowsEnabled = false
        document = Self.document(f)
        setNeedsLayout()
    }

    /// Une photo devient une page, dans le bon sens : elle se lit et s'agrandit comme les autres.
    static func document(_ f: Data) -> PDFDocument? {
        if let pdf = PDFDocument(data: f) { return pdf }
        guard let photo = UIImage(data: f) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = photo.scale
        format.opaque = true
        let droite = photo.imageOrientation == .up ? photo : UIGraphicsImageRenderer(size: photo.size, format: format).image { _ in photo.draw(at: .zero) }
        guard let page = PDFPage(image: droite) else { return nil }
        let pdf = PDFDocument()
        pdf.insert(page, at: 0)
        return pdf
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.width != large, document != nil else { return }
        large = bounds.width
        // Une page prend toute la largeur ; deux doigts l'agrandissent.
        let ajuste = scaleFactorForSizeToFit
        if ajuste > 0 {
            minScaleFactor = ajuste
            maxScaleFactor = ajuste * 4
            scaleFactor = ajuste
        }
        if debut > 0, let document, let p = document.page(at: min(debut, document.pageCount - 1)) { go(to: p) }
        defile = defileur?.observe(\.contentOffset) { [weak self] _, _ in
            Task { @MainActor in self?.noter() }
        }
        Task { [weak self] in self?.noter() }
    }

    /// Une page est vue quand son bas est passé à l'écran.
    private func noter() {
        guard let document, document.pageCount > 0, bounds.height > 80 else { return }
        var n = passees
        for i in 0..<document.pageCount {
            guard let p = document.page(at: i) else { continue }
            let cadre = convert(p.bounds(for: displayBox), from: p)
            if cadre.height > 40, cadre.maxY <= bounds.height + 12 { n.insert(i) }
        }
        guard n != passees || passees.isEmpty else { return }
        passees = n
        vues(n, document.pageCount)
    }

    /// Un écran plus bas, en gardant deux lignes de ce qu'on lisait.
    func descendre() {
        guard let s = defileur else { return }
        let fin = max(0, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: min(fin, s.contentOffset.y + s.bounds.height - 48)), animated: true)
    }
}

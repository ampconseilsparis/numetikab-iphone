import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// Un papier que le client envoie à quelqu'un : une page, prête à joindre à un mail.
struct PapierAEnvoyer: Transferable {
    let feuillet: Feuillet
    init(_ feuillet: Feuillet) { self.feuillet = feuillet }

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { papier in await papier.page() }
            .suggestedFileName { $0.feuillet.titre + ".pdf" }
    }

    /// La page, aux dimensions d'une feuille A4.
    @MainActor private func page() -> Data {
        let a4 = CGRect(x: 0, y: 0, width: 595, height: 842), sortie = NSMutableData()
        let dessin = ImageRenderer(content: FeuilletVue(feuillet: feuillet).scaleEffect(2.6).frame(width: a4.width, height: a4.height).background(.white))
        dessin.render { _, tracer in
            var cadre = a4
            guard let ecrit = CGDataConsumer(data: sortie), let pdf = CGContext(consumer: ecrit, mediaBox: &cadre, nil) else { return }
            pdf.beginPDFPage(nil)
            tracer(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }
        return sortie as Data
    }
}

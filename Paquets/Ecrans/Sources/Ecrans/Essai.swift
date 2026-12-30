import Noyau
import Robot
import SwiftUI

public struct Essai: View {
    public init() {}

    public var body: some View {
        VStack {
            Tete(.content, antenne: .jaune).frame(width: 142)
            Trajet(pas: [.init(id: 0, nom: "A", sous: "B"), .init(id: 1, nom: "C", sous: "D")], faits: 1)
        }
    }
}

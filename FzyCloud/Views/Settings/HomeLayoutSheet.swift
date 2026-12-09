import SwiftUI
import UIKit

/// "ترتيب الرئيسية": the home screen's sections as a list he drags into any order, each with a switch to show or
/// hide it. The status orb always stays at the top. Changes apply at once and stay on this phone.
struct HomeLayoutSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        List {
            Section {
                ForEach(model.homeOrder) { section in
                    HomeLayoutRow(
                        section: section,
                        shown: Binding(
                            get: { !model.homeHidden.contains(section) },
                            set: { model.setHomeSection(section, shown: $0) }
                        )
                    )
                }
                .onMove { source, destination in
                    model.moveHomeSections(from: source, to: destination)
                }
            } footer: {
                Text("اسحب من الخطوط عشان ترتّب، وطفّ القسم اللي ما تبيه. حالة السحابة تظل فوق دايم.")
            }

            Section {
                Button("رجّع الترتيب الأصلي") {
                    withAnimation(Motion.out(0.3)) { model.resetHomeLayout() }
                }
                .disabled(model.homeOrder == HomeSection.standard && model.homeHidden.isEmpty)
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(Palette.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            SheetHeader("ترتيب الرئيسية") {
                dismiss()
            }
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }
}

private struct HomeLayoutRow: View {
    private let section: HomeSection
    @Binding private var shown: Bool

    init(section: HomeSection, shown: Binding<Bool>) {
        self.section = section
        _shown = shown
    }

    var body: some View {
        Toggle(isOn: $shown) {
            Label {
                Text(section.title)
                    .foregroundStyle(shown ? Color.primary : Palette.inkMuted)
            } icon: {
                FzyGlyph(section.symbol)
                    .foregroundStyle(shown ? Color.accentColor : Palette.inkMuted)
            }
        }
        .tint(Palette.good)
        .accessibilityHint(shown ? "يطلع في الرئيسية" : "مخفي من الرئيسية")
    }
}

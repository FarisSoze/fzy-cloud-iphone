import SwiftUI

/// On Home under the orb while the PC answers (through its guard) but the Fzy Cloud program on it is closed:
/// one line saying so and "شغّل البرنامج". While it opens, a spinner; when it's back, the result for a few seconds.
struct AppPowerCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        let busy = model.appBusy
        let down = model.statusError?.isAppDown == true

        VStack(alignment: .leading, spacing: 12) {
            if let notice = model.appNotice, !busy {
                Notice(notice.text, tone: notice.tone)
                    .transition(.opacity)
            }

            if down || busy {
                Panel {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            if busy {
                                ProgressView()
                                    .controlSize(.small)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(busy ? "يشغّل البرنامج" : "برنامج Fzy Cloud مقفّل")
                                    .font(.headline)
                                    .foregroundStyle(Color.primary)
                                Text(busy
                                     ? "يرجع خلال دقيقة تقريبًا."
                                     : "الكمبيوتر شغّال ويسمعك، بس البرنامج اللي يتحكم بالسحابة مقفّل.")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.inkMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .contentTransition(.opacity)
                            }
                        }
                        .accessibilityElement(children: .combine)

                        Button {
                            Task { await model.startApp() }
                        } label: {
                            Label(busy ? "يشغّل…" : "شغّل البرنامج", systemImage: "power")
                        }
                        .buttonStyle(ProminentCapsule())
                        .disabled(busy)
                        .accessibilityHint("يطلب Face ID ثم يفتح برنامج Fzy Cloud على الكمبيوتر")
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: busy)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.appNotice)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: down)
    }
}

import SwiftUI

/// On Home under the orb while the PC answers but its cloud is off (freed memory, or Docker stopped):
/// one line saying so and "شغّل السحابة". While it starts, the PC's own progress line with a spinner;
/// when it's back, the result for a few seconds.
struct CloudPowerCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        let busy = model.cloudBusy
        let progress = model.cloudProgress

        VStack(alignment: .leading, spacing: 12) {
            if let notice = model.cloudNotice, !busy {
                Notice(notice.text, tone: notice.tone)
                    .transition(.opacity)
            }

            if model.status?.cloudOff == true || model.status?.engine == false || busy {
                Panel {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            if busy {
                                ProgressView()
                                    .controlSize(.small)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(busy ? "يشغّل السحابة" : "البرامج كلها موقفة")
                                    .font(.headline)
                                    .foregroundStyle(Color.primary)
                                Text(busy
                                     ? (progress ?? "ترجع البرامج خلال دقيقتين تقريبًا.")
                                     : "الكمبيوتر شغّال ويسمعك، بس السحابة طافية والذاكرة راجعة له.")
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.inkMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .contentTransition(.opacity)
                            }
                        }
                        .accessibilityElement(children: .combine)

                        Button {
                            Task { await model.startCloud() }
                        } label: {
                            Label(busy ? "يشغّل…" : "شغّل السحابة", systemImage: "power")
                        }
                        .buttonStyle(ProminentCapsule())
                        .disabled(busy)
                        .accessibilityHint("يطلب Face ID ثم يشغّل برامج السحابة على الكمبيوتر")
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: busy)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: model.cloudNotice)
        .animation(Motion.choose(Motion.out(0.25), reduceMotion: reduceMotion), value: progress)
    }
}

import SwiftUI

/// معرض للقطات المحاكي فقط: الودجت بمقاساته الحقيقية
struct GalleryView: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                tile(StepsView(data: .demo(), size: .small), 158, 158)
                tile(NeedsAccessView(), 158, 158)
            }
            tile(StepsView(data: .demo(), size: .medium), 338, 158)
            HStack(spacing: 20) {
                LockCircle(data: .demo(), goal: 10_000).frame(width: 66, height: 66)
                LockWide(data: .demo(), goal: 10_000, weight: 80).frame(width: 160, height: 66)
            }
            .padding(16).background(Color.gray.opacity(0.5), in: .rect(cornerRadius: 20))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page.ignoresSafeArea())
    }
    private func tile(_ v: some View, _ w: CGFloat, _ h: CGFloat) -> some View {
        v.padding(16).frame(width: w, height: h).background(Color.card, in: .rect(cornerRadius: 24))
    }
}

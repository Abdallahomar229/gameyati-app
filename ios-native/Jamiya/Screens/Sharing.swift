import SwiftUI

struct ShareItem: Identifiable {
    let id = UUID()
    let items: [Any]

    @MainActor static func image<V: View>(_ view: V) -> ShareItem? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.uiImage.map { ShareItem(items: [$0]) }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// The picture sent to the family group chat.
struct ScheduleCard: View {
    let group: Jamiya
    let brand: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text(group.title).font(.custom("IBMPlexSansArabic-Bold", fixedSize: 30))
                Text("القسط \(money(group.amount, group.currency)) للسهم \(group.rhythm.every)، والقبض \(money(group.pot, group.currency))").font(.custom("IBMPlexSansArabic-Medium", fixedSize: 16)).opacity(0.85)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 24).background(Tone.brand)
            ForEach(0..<group.rounds, id: \.self) { i in
                HStack(spacing: 14) {
                    Text("\(i + 1)").font(.custom("IBMPlexSansArabic-Bold", fixedSize: 17)).foregroundStyle(group.paidOut[i] == nil ? Tone.brand : Tone.goldInk)
                        .frame(width: 36, height: 36).background(group.paidOut[i] == nil ? Tone.tint : Tone.gold, in: Circle())
                    Text(group.holderNames(i)).font(.custom("IBMPlexSansArabic-SemiBold", fixedSize: 19)).foregroundStyle(Tone.ink)
                    Spacer()
                    Text(group.paidOut[i] == nil ? dayText(group.date(i), year: true) : "تم القبض").font(.custom("IBMPlexSansArabic-Medium", fixedSize: 16)).foregroundStyle(group.paidOut[i] == nil ? Tone.soft : Tone.green)
                }
                .padding(.horizontal, 22).frame(height: 54)
                .background(i % 2 == 0 ? Color.white : Tone.paper)
            }
            if brand { Text("نُظّمت بتطبيق جمعيتي").font(.custom("IBMPlexSansArabic-Medium", fixedSize: 15)).foregroundStyle(Tone.soft).padding(14) }
        }
        .frame(width: 540)
        .background(.white)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

/// A PDF with every round and who paid what.
enum Report {
    @MainActor static func make(_ group: Jamiya) -> URL? {
        let page = CGSize(width: 595, height: 842)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("jamiya-report.pdf")
        var box = CGRect(origin: .zero, size: page)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        // Each round needs a title line plus one line per member; keep whole rounds together where they fit.
        let perPage = max(1, 24 / (group.members.count + 2))
        for start in stride(from: 0, to: group.rounds, by: perPage) {
            let view = ReportPage(group: group, rounds: Array(start..<min(start + perPage, group.rounds)), first: start == 0).frame(width: page.width, height: page.height)
            ImageRenderer(content: view).render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return url
    }
}

private struct ReportPage: View {
    let group: Jamiya
    let rounds: [Int]
    let first: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if first {
                Text("تقرير «\(group.title)»").font(.custom("IBMPlexSansArabic-Bold", fixedSize: 22)).foregroundStyle(Tone.brand)
                Text("\(group.members.count) مشتركين، القبض \(money(group.pot, group.currency))، حتى \(dayText(Date(), year: true))").font(.custom("IBMPlexSansArabic-Regular", fixedSize: 12)).foregroundStyle(Tone.soft)
            }
            ForEach(rounds, id: \.self) { r in
                VStack(spacing: 0) {
                    HStack {
                        Text("الدور \(r + 1): \(group.holderNames(r))").font(.custom("IBMPlexSansArabic-SemiBold", fixedSize: 13))
                        Spacer()
                        Text(dayText(group.date(r), year: true)).font(.custom("IBMPlexSansArabic-Regular", fixedSize: 11))
                    }
                    .padding(.horizontal, 10).frame(height: 28).background(Tone.tint)
                    ForEach(group.members) { m in
                        HStack {
                            Text(m.name)
                            Spacer()
                            Text(money(group.paid(m, r), group.currency) + " من " + money(group.due(m), group.currency))
                            Text(group.status(m, r).label).foregroundStyle(group.status(m, r).ink).frame(width: 90, alignment: .trailing)
                        }
                        .font(.custom("IBMPlexSansArabic-Regular", fixedSize: 11)).padding(.horizontal, 10).frame(height: 22)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Tone.ink)
        .padding(36)
        .background(.white)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

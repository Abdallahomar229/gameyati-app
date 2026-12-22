import SwiftUI

struct PlusView: View {
    @EnvironmentObject private var plus: PlusStore
    @Environment(\.dismiss) private var dismiss
    @State private var plan: PlusStore.Plan = .yearly
    @State private var note: String?
    @State private var privacy = false
    private let perks = [("infinity", "نظّم أي عدد من الجمعيات معًا"), ("doc.richtext", "تقرير PDF بكل الأدوار والمدفوعات"),
                         ("photo", "صورة الجدول بدون اسم التطبيق"), ("rectangle.slash", "بلا إعلانات")]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(plus.active ? "«بلس» مفعّل، شكرًا لك" : "كل جمعياتك في مكان واحد").font(.plex(.bold, 26))
                        ForEach(perks, id: \.1) { icon, text in
                            Label { Text(text).font(.plex(.medium, 17)) } icon: { Image(systemName: icon).foregroundStyle(Tone.gold).frame(width: 26) }
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
                    .background(LinearGradient(colors: [Tone.brand, Tone.deep], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    if !plus.active { plans }
                }
                .padding(16)
            }
            .background(Tone.paper)
            .navigationTitle("جمعيتي بلس")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .navigationDestination(isPresented: $privacy) { PrivacyView() }
            .safeAreaInset(edge: .bottom) { footer }
        }
        .task { await plus.loadProducts() }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button("حسنًا", role: .cancel) {} }
    }

    private var plans: some View {
        VStack(spacing: 8) {
            ForEach(PlusStore.Plan.allCases) { option in
                let on = plan == option
                Button { plan = option } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(on ? Tone.brand : Tone.line)
                        Text(option.title).font(.plex(.semibold, 18)).foregroundStyle(Tone.ink)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(plus.products[option]?.displayPrice ?? "—").font(.plex(.bold, 18)).foregroundStyle(Tone.ink)
                            Text(option.period).font(.plex(.regular, 14)).foregroundStyle(Tone.soft)
                        }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 62)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Tone.brand : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if plus.loadFailed { Button("تعذّر تحميل الأسعار. حاول مرة أخرى") { Task { await plus.loadProducts() } }.font(.plex(.medium, 15)) }
            Text("يتجدد الاشتراك الشهري والسنوي تلقائيًا بالسعر نفسه ما لم تلغه قبل موعد التجديد بـ 24 ساعة من إعدادات حساب Apple. «مدى الحياة» دفعة واحدة بلا تجديد.")
                .font(.plex(.regular, 14)).foregroundStyle(Tone.soft).multilineTextAlignment(.center).padding(.top, 4)
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if !plus.active {
                Button {
                    Task {
                        switch await plus.buy(plan) {
                        case .done: Feel.done(); dismiss()
                        case .cancelled: break
                        case .message(let text): note = text
                        }
                    }
                } label: { if plus.busy { ProgressView().tint(.white) } else { Text(plan == .lifetime ? "اشترِ مدى الحياة" : "اشترك") } }
                    .buttonStyle(MainButton()).disabled(plus.busy || plus.products[plan] == nil)
                Button("استعادة المشتريات") { Task { note = await plus.restore() } }.font(.plex(.semibold, 16)).frame(minHeight: 34)
            }
            HStack(spacing: 20) {
                Link("شروط الاستخدام", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Button("سياسة الخصوصية") { privacy = true }
            }
            .font(.plex(.medium, 14)).foregroundStyle(Tone.soft)
        }
        .padding(16).background(Tone.paper)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var vault: Vault
    @Environment(\.dismiss) private var dismiss
    @State private var ask = false
    @State private var noPasscode = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("تنبيه يوم الدفع ويوم القبض", isOn: $vault.remind).onChange(of: vault.remind) { on in if on { Task { _ = await Reminders.ask() } } }
                    if vault.remind {
                        Picker("ساعة التنبيه", selection: $vault.remindHour) { ForEach(7..<23) { h in Text("\(h):00").tag(h) } }
                    }
                } footer: { Text("التنبيهات تعمل على جهازك دون إنترنت.").font(.plex(.regular, 14)) }
                Section {
                    Toggle("قفل التطبيق ببصمة الوجه أو الرمز", isOn: Binding(get: { vault.locked }, set: { on in
                        if on && !DeviceLock.available { noPasscode = true } else { vault.locked = on }
                    }))
                }
                Section {
                    NavigationLink("سياسة الخصوصية") { PrivacyView() }
                    Link("تواصل معنا", destination: URL(string: "mailto:hello@outboxar.com")!)
                    LabeledContent("الإصدار", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
                Section { Button("حذف كل البيانات", role: .destructive) { ask = true } }
            }
            .font(.plex(.regular, 17))
            .scrollContentBackground(.hidden)
            .background(Tone.paper)
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
            .alert("نحذف كل الجمعيات؟", isPresented: $ask) {
                Button("حذف", role: .destructive) { vault.groups = [] }
                Button("إلغاء", role: .cancel) {}
            } message: { Text("لا يمكن التراجع. مشترياتك لا تتأثر.") }
            .alert("فعّل رمز المرور على هاتفك أولًا", isPresented: $noPasscode) {
                Button("حسنًا", role: .cancel) {}
            } message: { Text("يستخدم القفل بصمة الوجه أو رمز مرور الهاتف نفسه.") }
        }
    }
}

struct PrivacyView: View {
    private let parts = [
        ("بياناتك على جهازك فقط", "لا يحتاج «جمعيتي» إلى حساب، ولا يرسل بيانات جمعياتك إلى أي خادم. الأسماء والأرقام والمدفوعات محفوظة على جهازك، وتُحذف إذا حذفت التطبيق أو اخترت «حذف كل البيانات»."),
        ("التطبيق لا يتعامل مع الأموال", "«جمعيتي» أداة للتنظيم والتسجيل. لا يحوّل أموالًا ولا يحتفظ بها، والتعامل المالي بين المشتركين أنفسهم."),
        ("جهات الاتصال", "عند اختيار مشترك من جهات الاتصال يصل إلى التطبيق الشخص الذي اخترته فقط، ولا يطّلع على بقية جهاتك."),
        ("المشاركة", "تُفتح قائمة المشاركة أو واتساب والرسالة جاهزة، وأنت من يقرر إرسالها."),
        ("بصمة الوجه", "إذا فعّلت القفل، يتحقق نظام iOS من هويتك ويخبر التطبيق بالنتيجة فقط."),
        ("الإعلانات", "تعرض النسخة المجانية إعلانات قليلة عبر Google AdMob، وقد يجمع AdMob بيانات تقنية عن الجهاز وفق سياسة خصوصية Google. لا يصل إليه شيء من بيانات جمعياتك. «بلس» يزيل الإعلانات."),
        ("المشتريات", "تتم عبر App Store، ولا نحصل على بيانات الدفع."),
        ("التواصل", "hello@outboxar.com")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(parts, id: \.0) { title, text in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.plex(.bold, 18))
                        Text(text).font(.plex(.regular, 16)).foregroundStyle(Tone.soft)
                    }
                }
                Text("آخر تحديث: ديسمبر 2026").font(.plex(.regular, 14)).foregroundStyle(Tone.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
        .background(Tone.paper)
        .navigationTitle("سياسة الخصوصية")
        .navigationBarTitleDisplayMode(.inline)
    }
}

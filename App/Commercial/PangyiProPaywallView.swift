import SwiftUI
import PangyiCore

/// App Store Guideline 3.1.1 & 3.1.2 compliant Pro Paywall and Membership Center.
struct PangyiProPaywallView: View {
    let ru: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var proManager: ProMembershipManager
    @EnvironmentObject private var account: AccountSessionObservable

    @State private var selectedSKU: ProProductID = .yearly
    @State private var showRedeemSection = false
    @State private var redeemCodeInput = ""
    @State private var pasteNotice: String?

    private var activeBearerToken: String? {
        account.session?.token
    }

    private var goldGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.12, green: 0.25, blue: 0.62),
                Color(red: 0.06, green: 0.45, blue: 0.62)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    heroHeader
                    trustBadgesStrip
                    quotaSummaryCard
                    benefitsCard
                    planPickerSection
                    purchaseActionBar
                    if let banner = proManager.statusBanner {
                        feedbackPill(text: banner, tint: .green, icon: "checkmark.circle.fill")
                    }
                    if let err = proManager.errorMessage {
                        feedbackPill(text: err, tint: .orange, icon: "exclamationmark.triangle.fill")
                    }
                    crossPlatformRedeemDisclosure
                    legalComplianceFooter
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(ru ? "Pangyi Pro" : "旁译 Pro 会员")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .task {
                await proManager.refreshAll(bearerToken: activeBearerToken)
            }
        }
    }

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: proManager.isPro ? "crown.fill" : "sparkles")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.yellow)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(proManager.isPro
                         ? (ru ? "Pangyi Pro активен" : "旁译 Pro 尊享会员已生效")
                         : (ru ? "Откройте весь потенциал Pangyi" : "解锁旁译俄语 Pro 全部高阶能力"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(proManager.entitlement.formattedExpiry(ru: ru))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.86))
                }
                Spacer()
            }

            if proManager.isPro, let days = proManager.entitlement.remainingDays(), days <= 7 {
                Label(
                    ru ? "Срок Pro истекает через \(days) дн." : "续费提醒：当前 Pro 剩余 \(days) 天，可提前续订顺延",
                    systemImage: "clock.badge.exclamationmark.fill"
                )
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color(red: 1.0, green: 0.96, blue: 0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.16), in: Capsule())
            }

            Text(ru
                 ? "210 000+ оффлайн-слов и базовые уроки всегда бесплатны. Pro увеличивает лимиты перевода, открывает безлимитные движки и единую синхронизацию iOS ⇄ Android."
                 : "21 万离线词典与基础学习永久免费无广告。升级 Pro 享受每日 100 次在线翻译、无限自定义词典/AI 引擎、全量进阶考级词书与 iOS ⇄ Android 跨端权益互通。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(goldGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var trustBadgesStrip: some View {
        let items: [(String, String)] = ru
            ? [("checkmark.shield.fill", "Apple Pay"), ("nosign", "0 рекламы"), ("arrow.triangle.2.circlepath", "iOS ⇄ Android")]
            : [("checkmark.shield.fill", "随时可取消"), ("nosign", "纯净零广告"), ("arrow.triangle.2.circlepath", "iOS ⇄ Android 互通")]
        return HStack(spacing: 8) {
            ForEach(items, id: \.1) { icon, label in
                HStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color("PangyiAccent"))
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .padding(.horizontal, 6)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private var quotaSummaryCard: some View {
        let q = proManager.entitlement.quota
        let progress = q.translateLimit > 0
            ? min(1.0, Double(q.translateUsed) / Double(q.translateLimit))
            : 0.0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(ru ? "Онлайн-переводы сегодня" : "今日在线翻译配额", systemImage: "speedometer")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(q.translateUsed) / \(q.translateLimit)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color("PangyiAccent"))
            }
            ProgressView(value: progress)
                .tint(proManager.isPro ? .teal : Color("PangyiAccent"))
            HStack {
                Text(proManager.isPro
                     ? (ru ? "Тариф Pro · расширенный приоритетный лимит" : "Pro 会员专享高配额通道")
                     : (ru ? "Бесплатный тариф (10/день) · Pro даёт 100/день" : "免费版每日 10 次 · 升级 Pro 立即提至 100 次/天"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Преимущества Pro" : "Pro 专属权益对比")
                .font(.subheadline.weight(.bold))
                .padding(.bottom, 2)

            ForEach(ProFeature.allCases) { feature in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: feature.symbolName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(width: 28, height: 28)
                        .background(Color("PangyiAccent").opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.title(ru: ru))
                            .font(.subheadline.weight(.semibold))
                        Text(feature.detail(ru: ru))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var planPickerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ru ? "Выберите план" : "选择订阅或买断方案")
                .font(.subheadline.weight(.bold))

            ForEach([ProProductID.yearly, .lifetime, .monthly]) { sku in
                let isSelected = selectedSKU == sku
                Button {
                    withAnimation(.snappy) { selectedSKU = sku }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Color("PangyiAccent") : .secondary)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(sku.title(ru: ru))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                if let badge = sku.badge(ru: ru) {
                                    Text(badge)
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            sku == .yearly ? Color.orange.opacity(0.18) : Color.teal.opacity(0.16),
                                            in: Capsule()
                                        )
                                        .foregroundStyle(sku == .yearly ? .orange : .teal)
                                }
                            }
                            Text(sku.subtitle(ru: ru, introEligible: proManager.yearlyIntroEligible))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Text(proManager.displayPrice(for: sku, ru: ru))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                isSelected ? Color("PangyiAccent") : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pro.plan.\(sku.planId)")
            }
        }
    }

    private var purchaseActionBar: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    await proManager.purchase(selectedSKU, bearerToken: activeBearerToken, ru: ru)
                }
            } label: {
                HStack(spacing: 8) {
                    if proManager.isPurchasing {
                        ProgressView().tint(.white)
                    }
                    Text(selectedSKU.ctaTitle(
                        displayPrice: proManager.displayPrice(for: selectedSKU, ru: ru),
                        introEligible: proManager.yearlyIntroEligible,
                        ru: ru
                    ))
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 12)
                .background(goldGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(proManager.isPurchasing)
            .accessibilityIdentifier("pro.purchaseButton")

            HStack(spacing: 16) {
                Button {
                    Task {
                        await proManager.restorePurchases(bearerToken: activeBearerToken, ru: ru)
                    }
                } label: {
                    Text(ru ? "Восстановить покупки" : "恢复已购项目")
                        .font(.footnote.weight(.semibold))
                }
                .disabled(proManager.isPurchasing)
                .accessibilityIdentifier("pro.restoreButton")

                if activeBearerToken != nil {
                    Text("·").foregroundStyle(.secondary)
                    Button {
                        Task {
                            if let token = activeBearerToken {
                                await proManager.refreshFromServer(bearerToken: token)
                            }
                        }
                    } label: {
                        Text(ru ? "Синхронизировать статус" : "同步云端会员状态")
                            .font(.footnote.weight(.semibold))
                    }
                    .disabled(proManager.isSyncingCloud)
                }
            }
        }
    }

    private var crossPlatformRedeemDisclosure: some View {
        DisclosureGroup(
            isExpanded: $showRedeemSection,
            content: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ru
                         ? "Если у вас уже есть код активации для вашего аккаунта Pangyi, введите его ниже после входа."
                         : "若你已持有活动或跨端账号兑换码，登录旁译账号后可在此绑定激活。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            TextField(ru ? "Например: PY-XXXX-XXXX-XXXX" : "输入兑换码（如 PY-XXXX-XXXX-XXXX）", text: $redeemCodeInput)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .onChange(of: redeemCodeInput) { _, newValue in
                                    pasteNotice = nil
                                    if let extracted = ProEntitlementStore.findRedeemCode(in: newValue), extracted != newValue {
                                        redeemCodeInput = extracted
                                    }
                                }
                            if !redeemCodeInput.isEmpty {
                                Button {
                                    redeemCodeInput = ""
                                    pasteNotice = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ru ? "Очистить" : "清空")
                            }
                        }
                        .padding(10)
                        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        Button {
                            #if canImport(UIKit)
                            let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                            if clip.isEmpty {
                                pasteNotice = ru ? "Буфер обмена пуст." : "剪贴板为空。"
                            } else if let extracted = ProEntitlementStore.findRedeemCode(in: clip) {
                                redeemCodeInput = extracted
                                pasteNotice = ru ? "Код распознан: \(extracted)" : "已自动提取兑换码：\(extracted)"
                            } else {
                                pasteNotice = ru
                                    ? "Код формата PY-XXXX-XXXX-XXXX в буфере не найден."
                                    : "剪贴板中未识别到 PY-XXXX-XXXX-XXXX 兑换码。"
                            }
                            #endif
                        } label: {
                            Label(ru ? "Вставить" : "粘贴", systemImage: "doc.on.clipboard")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 10)
                                .background(Color("PangyiAccent").opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                        .buttonStyle(.plain)
                    }

                    if ProEntitlementStore.isCompleteRedeemCode(redeemCodeInput) {
                        Label(
                            ru ? "Формат кода корректен — можно активировать." : "兑换码格式完整，可立即验证激活。",
                            systemImage: "checkmark.seal.fill"
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                    } else if let notice = pasteNotice {
                        Text(notice)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task {
                            let cleaned = ProEntitlementStore.extractRedeemCode(from: redeemCodeInput)
                            let ok = await proManager.redeemCode(cleaned, bearerToken: activeBearerToken, ru: ru)
                            if ok {
                                redeemCodeInput = ""
                                pasteNotice = nil
                            }
                        }
                    } label: {
                        Text(ru ? "Активировать код" : "立即验证并激活")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)
                    .disabled(proManager.isSyncingCloud || redeemCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 8)
            },
            label: {
                Label(
                    ru ? "У меня уже есть код активации" : "已有兑换码？点此验证激活",
                    systemImage: "ticket.fill"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        )
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var legalComplianceFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ru
                 ? "Оплата списывается с учётной записи Apple ID при подтверждении покупки. Подписка продлевается автоматически, если не отключить автопродление минимум за 24 часа до окончания текущего периода в настройках Apple ID."
                 : "订阅说明：确认购买后费用将从你的 Apple ID 账户扣除；自动续费订阅将在当前周期结束前 24 小时内自动续订，你可随时在「系统设置 → Apple ID → 订阅」中管理或取消。终身买断为一次性付费，不会自动续费。")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 14) {
                if let privacyURL = URL(string: BillingLegalLinks.default.privacyPolicy) {
                    Link(ru ? "Приватность" : "隐私政策", destination: privacyURL)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                if let termsURL = URL(string: BillingLegalLinks.default.termsOfService) {
                    Link(ru ? "Условия" : "服务条款", destination: termsURL)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                if let manageURL = URL(string: BillingLegalLinks.appleManageSubscriptions) {
                    Link(ru ? "Подписки Apple" : "管理 Apple 订阅", destination: manageURL)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func feedbackPill(text: String, tint: Color, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

private extension Color {
    init(onboardingHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

private enum OnboardingPalette {
    static let background = AppTheme.background
    static let card = AppTheme.elevatedSurface
    static let ink = AppTheme.primaryText
    static let muted = AppTheme.secondaryText
    static let accent = Color(onboardingHex: 0x3B6B50)
    static let skeleton = AppTheme.subtleFill
}

private struct OnboardingTopic: Identifiable {
    let name: LocalizedStringResource
    let identifier: String
    let color: UInt32
    let symbol: String

    var id: String { identifier }

    static let all: [OnboardingTopic] = [
        OnboardingTopic(name: "Fiction", identifier: "fiction", color: 0xD9E5F5, symbol: "book"),
        OnboardingTopic(name: "Classics", identifier: "classics", color: 0xF1E1CD, symbol: "building.columns"),
        OnboardingTopic(name: "Science", identifier: "science", color: 0xD5E7DF, symbol: "atom"),
        OnboardingTopic(name: "Philosophy", identifier: "philosophy", color: 0xE0DAF1, symbol: "lightbulb"),
        OnboardingTopic(name: "Economics", identifier: "economics", color: 0xF3EAC0, symbol: "chart.bar"),
        OnboardingTopic(name: "History", identifier: "history", color: 0xF0D8D3, symbol: "clock.arrow.circlepath"),
        OnboardingTopic(name: "Poetry", identifier: "poetry", color: 0xDDE9C9, symbol: "leaf"),
        OnboardingTopic(name: "Adventure", identifier: "adventure", color: 0xF6D9C4, symbol: "safari"),
        OnboardingTopic(name: "Mystery", identifier: "mystery", color: 0xD6DDEB, symbol: "magnifyingglass"),
        OnboardingTopic(name: "Drama", identifier: "drama", color: 0xEFD3E0, symbol: "theatermasks")
    ]
}

private struct OnboardingFlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }

        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private extension View {
    func onboardingRise(_ isVisible: Bool, delay: Double) -> some View {
        opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 18)
            .animation(
                .spring(response: 0.6, dampingFraction: 0.85).delay(delay),
                value: isVisible
            )
    }
}

private struct OnboardingTheme {
    let background: Color
    let foreground: Color
    let muted: Color
    let buttonBackground: Color
    let buttonForeground: Color
    let progressInactive: Color
    let progressActive: Color

    private static let cream = Color(onboardingHex: 0xF6F3E8)

    static let all: [OnboardingTheme] = [
        OnboardingTheme(
            background: Color(onboardingHex: 0x2F5A43),
            foreground: cream,
            muted: cream.opacity(0.78),
            buttonBackground: cream,
            buttonForeground: Color(onboardingHex: 0x1E3A2B),
            progressInactive: .white.opacity(0.28),
            progressActive: .white
        ),
        OnboardingTheme(
            background: Color(onboardingHex: 0x1F2740),
            foreground: cream,
            muted: cream.opacity(0.74),
            buttonBackground: Color(onboardingHex: 0xF6DC7A),
            buttonForeground: Color(onboardingHex: 0x1F2740),
            progressInactive: .white.opacity(0.28),
            progressActive: .white
        ),
        OnboardingTheme(
            background: AppTheme.background,
            foreground: OnboardingPalette.ink,
            muted: OnboardingPalette.muted,
            buttonBackground: OnboardingPalette.ink,
            buttonForeground: .white,
            progressInactive: AppTheme.divider,
            progressActive: OnboardingPalette.ink
        ),
        OnboardingTheme(
            background: OnboardingPalette.background,
            foreground: OnboardingPalette.ink,
            muted: Color(onboardingHex: 0x5E5A4F),
            buttonBackground: OnboardingPalette.ink,
            buttonForeground: .white,
            progressInactive: OnboardingPalette.ink.opacity(0.16),
            progressActive: OnboardingPalette.ink
        ),
        OnboardingTheme(
            background: Color(onboardingHex: 0x3B6B50),
            foreground: cream,
            muted: cream.opacity(0.8),
            buttonBackground: cream,
            buttonForeground: Color(onboardingHex: 0x1E3A2B),
            progressInactive: .white.opacity(0.28),
            progressActive: .white
        )
    ]
}

struct OnboardingView: View {
    @EnvironmentObject private var coordinator: AppCoordinator

    @State private var step = 0
    @State private var isMovingForward = true
    @State private var selectedTopics: Set<String> = []

    private let finalStep = 4
    private let interestsStep = 3

    private var theme: OnboardingTheme {
        OnboardingTheme.all[step]
    }

    var body: some View {
        ZStack {
            theme.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                OnboardingProgressBar(
                    step: step,
                    count: OnboardingTheme.all.count,
                    activeColor: theme.progressActive,
                    inactiveColor: theme.progressInactive
                )
                OnboardingTopBar(
                    canSkip: step < interestsStep,
                    color: theme.muted,
                    skip: { go(to: interestsStep) }
                )

                ZStack {
                    slide
                        .id(step)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: isMovingForward ? .trailing : .leading)
                                    .combined(with: .opacity),
                                removal: .move(edge: isMovingForward ? .leading : .trailing)
                                    .combined(with: .opacity)
                            )
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                OnboardingBottomBar(
                    title: buttonTitle,
                    selectionCount: step == interestsStep ? selectedTopics.count : nil,
                    isEnabled: step != interestsStep || !selectedTopics.isEmpty,
                    theme: theme,
                    action: next
                )
            }

            if step == finalStep {
                OnboardingConfettiView()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: step)
        .simultaneousGesture(
            DragGesture(minimumDistance: 40)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else {
                        return
                    }
                    if value.translation.width < 0, step < interestsStep {
                        go(to: step + 1)
                    } else if value.translation.width > 0 {
                        go(to: step - 1)
                    }
                }
        )
    }

    @ViewBuilder
    private var slide: some View {
        switch step {
        case 0:
            OnboardingIntroSlide(theme: theme)
        case 1:
            OnboardingNotesSlide(theme: theme)
        case 2:
            OnboardingOfflineSlide(theme: theme)
        case 3:
            OnboardingInterestsSlide(
                theme: theme,
                selectedTopics: $selectedTopics
            )
        default:
            OnboardingDoneSlide(
                theme: theme,
                selectedTopicIdentifiers: selectedTopics
            )
        }
    }

    private var buttonTitle: LocalizedStringResource {
        if step == finalStep {
            return "Get Started"
        }
        if step == interestsStep, selectedTopics.isEmpty {
            return "Pick at least one"
        }
        return "Continue"
    }

    private func next() {
        if step == finalStep {
            ReadingInterestPreferences.save(selectedTopics)
            coordinator.completeOnboarding()
        } else {
            go(to: step + 1)
        }
    }

    private func go(to target: Int) {
        let destination = max(0, min(finalStep, target))
        guard destination != step else { return }
        isMovingForward = destination > step
        step = destination
    }
}

private struct OnboardingProgressBar: View {
    let step: Int
    let count: Int
    let activeColor: Color
    let inactiveColor: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? activeColor : inactiveColor)
                    .frame(height: 4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(step + 1) of \(count)")
    }
}

private struct OnboardingTopBar: View {
    let canSkip: Bool
    let color: Color
    let skip: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button("Skip", action: skip)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(minWidth: 44, minHeight: 44)
                .opacity(canSkip ? 1 : 0)
                .disabled(!canSkip)
        }
        .padding(.horizontal, 20)
        .frame(height: 48)
    }
}

private struct OnboardingBottomBar: View {
    let title: LocalizedStringResource
    let selectionCount: Int?
    let isEnabled: Bool
    let theme: OnboardingTheme
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Button(action: action) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.headline.weight(.bold))
                    Image(systemName: "arrow.right")
                        .font(.headline.weight(.bold))
                }
                .foregroundStyle(theme.buttonForeground)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 58)
                .background(Capsule().fill(theme.buttonBackground))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 6)
            }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.4)

//            if let selectionCount, selectionCount > 0 {
//                Text("\(selectionCount) selected")
//                    .font(.caption)
//                    .foregroundStyle(theme.muted)
//            } else {
//                Text(" ")
//                    .font(.caption)
//            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

private struct OnboardingSlideCopy: View {
    let theme: OnboardingTheme
    let kicker: LocalizedStringResource
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    var centered = false

    @State private var isVisible = false

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 0) {
            Text(kicker)
                .font(.caption.weight(.bold))
                .tracking(2.4)
                .foregroundStyle(theme.muted)
                .onboardingRise(isVisible, delay: 0.05)

            Text(title)
                .font(.largeTitle.weight(.heavy))
                .fontDesign(.serif)
                .foregroundStyle(theme.foreground)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .onboardingRise(isVisible, delay: 0.13)

            Text(message)
                .font(.body)
                .foregroundStyle(theme.muted)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .onboardingRise(isVisible, delay: 0.21)
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        .padding(.horizontal, 28)
        .onAppear {
            isVisible = true
        }
    }
}

private struct OnboardingGlowCircle: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color, .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 170
                )
            )
            .frame(width: 340, height: 340)
            .accessibilityHidden(true)
    }
}

private struct OnboardingMiniCover: View {
    let title: String
    let author: String
    let background: UInt32
    let foreground: UInt32
    var titleSize: CGFloat = 13

    var body: some View {
        VStack(spacing: 6) {
            Rectangle().frame(width: 26, height: 2)
            Text(title)
                .font(.system(size: titleSize, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
            Rectangle().frame(width: 26, height: 2)
            Text(author)
                .font(.caption2.weight(.semibold))
                .fontDesign(.serif)
        }
        .foregroundStyle(Color(onboardingHex: foreground))
        .padding(8)
        .frame(width: 96, height: 144)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(onboardingHex: background))
        )
        .shadow(color: .black.opacity(0.3), radius: 14, y: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) by \(author)")
    }
}

private struct OnboardingIntroSlide: View {
    let theme: OnboardingTheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                OnboardingGlowCircle(color: .white.opacity(0.14))
                OnboardingIntroSparkles()
                OnboardingCoverFan()

                VStack {
                    Spacer()
                    Text("Free · Public domain")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(onboardingHex: 0x1E3A2B))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color(onboardingHex: 0xF6F3E8)))
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            OnboardingSlideCopy(
                theme: theme,
                kicker: "WELCOME",
                title: "Every classic, free forever",
                message: "Discover thousands of books, all just a tap away."
            )
            Spacer().frame(height: 12)
        }
    }
}

private struct OnboardingIntroSparkles: View {
    private struct Sparkle: Identifiable {
        let id: Int
        let symbol: String
        let size: CGFloat
        let x: CGFloat
        let y: CGFloat
        let opacity: Double
    }

    private let sparkles = [
        Sparkle(id: 0, symbol: "sparkles", size: 20, x: -142, y: -76, opacity: 0.9),
        Sparkle(id: 1, symbol: "star.fill", size: 9, x: -112, y: 78, opacity: 0.7),
        Sparkle(id: 2, symbol: "sparkle", size: 16, x: 138, y: -62, opacity: 0.85),
        Sparkle(id: 3, symbol: "star.fill", size: 7, x: 154, y: 54, opacity: 0.65),
        Sparkle(id: 4, symbol: "sparkle", size: 10, x: 92, y: -112, opacity: 0.55)
    ]

    var body: some View {
        ZStack {
            ForEach(sparkles) { sparkle in
                Image(systemName: sparkle.symbol)
                    .font(.system(size: sparkle.size, weight: .semibold))
                    .foregroundStyle(.white.opacity(sparkle.opacity))
                    .offset(x: sparkle.x, y: sparkle.y)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct OnboardingCoverFan: View {
    private struct Item: Identifiable {
        let id: Int
        let title: String
        let author: String
        let background: UInt32
        let foreground: UInt32
        let x: CGFloat
        let y: CGFloat
        let rotation: Double
        let order: Int
        var titleSize: CGFloat = 13
        var scale: CGFloat = 1
    }

    private let items = [
        Item(id: 0, title: "Dracula", author: "Bram Stoker", background: 0x1B2A4A, foreground: 0xE9D49A, x: -128, y: 34, rotation: -16, order: 1),
        Item(id: 1, title: "Romeo &\nJuliet", author: "W. Shakespeare", background: 0xC73B2B, foreground: 0xFBE9D0, x: 128, y: 34, rotation: 16, order: 4),
        Item(id: 2, title: "Alice in\nWonderland", author: "Lewis Carroll", background: 0xC9B69B, foreground: 0x3A2A1A, x: -64, y: 10, rotation: -8, order: 2),
        Item(id: 3, title: "Franken-\nstein", author: "Mary Shelley", background: 0xA9B88A, foreground: 0x2B3320, x: 64, y: 10, rotation: 8, order: 3),
        Item(id: 4, title: "MOBY\nDICK", author: "Herman Melville", background: 0x141413, foreground: 0xF3F1E8, x: 0, y: -6, rotation: 0, order: 0, titleSize: 19, scale: 1.14)
    ]

    @State private var hasAppeared = false
    @State private var isFloating = false

    var body: some View {
        ZStack {
            ForEach(items) { item in
                OnboardingMiniCover(
                    title: item.title,
                    author: item.author,
                    background: item.background,
                    foreground: item.foreground,
                    titleSize: item.titleSize
                )
                .scaleEffect(item.scale)
                .rotationEffect(.degrees(hasAppeared ? item.rotation : 0))
                .offset(x: hasAppeared ? item.x : 0, y: hasAppeared ? item.y : 70)
                .opacity(hasAppeared ? 1 : 0)
                .animation(
                    .spring(response: 0.75, dampingFraction: 0.72)
                        .delay(Double(item.order) * 0.11),
                    value: hasAppeared
                )
                .offset(y: isFloating ? -9 : 0)
                .animation(
                    .easeInOut(duration: 2.4)
                        .repeatForever(autoreverses: true)
                        .delay(Double(item.order) * 0.3),
                    value: isFloating
                )
                .zIndex(item.order == 0 ? 1 : 0)
            }
        }
        .onAppear {
            hasAppeared = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                isFloating = true
            }
        }
    }
}

private struct OnboardingRibbon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY * 0.78))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct OnboardingNotesSlide: View {
    let theme: OnboardingTheme

    @State private var isHighlighted = false
    @State private var isNoteShown = false

    private var pageText: AttributedString {
        var text = AttributedString(
            "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife."
        )
        if let range = text.range(of: "a single man in possession of a good fortune") {
            text[range].backgroundColor = isHighlighted
                ? Color(onboardingHex: 0xF6DC7A)
                : .clear
        }
        return text
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                OnboardingGlowCircle(color: Color(onboardingHex: 0xF6DC7A).opacity(0.16))

                ZStack(alignment: .topTrailing) {
                    Text(pageText)
                        .font(.body)
                        .fontDesign(.serif)
                        .lineSpacing(6)
                        .foregroundStyle(Color(onboardingHex: 0x2B2A26))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 24)
                        .frame(width: 268, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(onboardingHex: 0xFBF8EE))
                        )
                        .shadow(color: .black.opacity(0.4), radius: 18, y: 12)

                    OnboardingRibbon()
                        .fill(Color(onboardingHex: 0xC73B2B))
                        .frame(width: 22, height: 48)
                        .padding(.trailing, 22)
                        .offset(y: -6)
                }
                .rotationEffect(.degrees(-3))
                .offset(x: -14)

                VStack(alignment: .leading, spacing: 4) {
                    Text("YOUR NOTE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(OnboardingPalette.accent)
                    Text("The famous opening. Pure irony from line one.")
                        .font(.caption)
                        .foregroundStyle(OnboardingPalette.ink)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .frame(width: 184, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(OnboardingPalette.card)
                )
                .shadow(color: .black.opacity(0.35), radius: 13, y: 8)
                .rotationEffect(.degrees(3))
                .scaleEffect(isNoteShown ? 1 : 0.6, anchor: .bottomTrailing)
                .opacity(isNoteShown ? 1 : 0)
                .offset(x: 62, y: 62)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            OnboardingSlideCopy(
                theme: theme,
                kicker: "READ & REMEMBER",
                title: "Highlight it. Make it yours.",
                message: "Select any line to add a note. Everything lives together in your Notes tab."
            )
            Spacer().frame(height: 12)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(900))
            isHighlighted = true
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) {
                isNoteShown = true
            }
        }
    }
}

private struct OnboardingOfflineSlide: View {
    let theme: OnboardingTheme

    @State private var progress: CGFloat = 0
    @State private var isChecked = false
    @State private var isBadgeShown = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                OnboardingGlowCircle(color: .white.opacity(0.55))

                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 30)
                        .fill(OnboardingPalette.ink)
                        .frame(width: 156, height: 228)
                        .overlay {
                            RoundedRectangle(cornerRadius: 22)
                                .fill(OnboardingPalette.card)
                                .padding(10)
                                .overlay {
                                    VStack(spacing: 10) {
                                        ZStack {
                                            Circle()
                                                .stroke(OnboardingPalette.skeleton, lineWidth: 7)
                                            Circle()
                                                .trim(from: 0, to: progress)
                                                .stroke(
                                                    OnboardingPalette.accent,
                                                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                                                )
                                                .rotationEffect(.degrees(-90))
                                            Image(systemName: "checkmark")
                                                .font(.title.weight(.bold))
                                                .foregroundStyle(OnboardingPalette.accent)
                                                .scaleEffect(isChecked ? 1 : 0.3)
                                                .opacity(isChecked ? 1 : 0)
                                        }
                                        .frame(width: 72, height: 72)

                                        Text("Downloaded")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(OnboardingPalette.ink)
                                        Text("Frankenstein · EPUB")
                                            .font(.caption)
                                            .foregroundStyle(OnboardingPalette.muted)
                                    }
                                }
                        }
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 14)

                    Image(systemName: "wifi.slash")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(OnboardingPalette.ink)
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(.white))
                        .shadow(color: .black.opacity(0.18), radius: 10, y: 6)
                        .scaleEffect(isBadgeShown ? 1 : 0.3)
                        .opacity(isBadgeShown ? 1 : 0)
                        .offset(x: 30, y: -16)
                }

                VStack {
                    Spacer()
                    Text("Works without internet")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(OnboardingPalette.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(.white))
                        .shadow(color: .black.opacity(0.12), radius: 7, y: 3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("A downloaded book available without internet")

            OnboardingSlideCopy(
                theme: theme,
                kicker: "OFFLINE",
                title: "Download once, read anywhere",
                message: "On a plane, on a train, or off the grid. Your books stay on your device."
            )
            Spacer().frame(height: 12)
        }
        .task {
            withAnimation(.easeInOut(duration: 1.5).delay(0.6)) {
                progress = 1
            }
            try? await Task.sleep(for: .milliseconds(1_200))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                isBadgeShown = true
            }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                isChecked = true
            }
        }
    }
}

private struct OnboardingInterestsSlide: View {
    let theme: OnboardingTheme
    @Binding var selectedTopics: Set<String>

    @State private var isVisible = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                OnboardingSlideCopy(
                    theme: theme,
                    kicker: "MAKE IT PERSONAL",
                    title: "What do you like to read?",
                    message: "Pick a few and we’ll show them first. You can change this anytime."
                )
                .padding(.top, 22)

                OnboardingFlowLayout(spacing: 10) {
                    ForEach(OnboardingTopic.all) { topic in
                        OnboardingTopicChip(
                            topic: topic,
                            isSelected: selectedTopics.contains(topic.identifier),
                            isVisible: isVisible,
                            animationDelay: animationDelay(for: topic)
                        ) {
                            toggle(topic)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }
        }
        .scrollIndicators(.hidden)
        .onAppear {
            isVisible = true
        }
    }

    private func animationDelay(for topic: OnboardingTopic) -> Double {
        let index = OnboardingTopic.all.firstIndex { $0.id == topic.id } ?? 0
        return Double(index) * 0.055 + 0.2
    }

    private func toggle(_ topic: OnboardingTopic) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif

        if selectedTopics.contains(topic.identifier) {
            selectedTopics.remove(topic.identifier)
        } else {
            selectedTopics.insert(topic.identifier)
        }
    }
}

private struct OnboardingTopicChip: View {
    let topic: OnboardingTopic
    let isSelected: Bool
    let isVisible: Bool
    let animationDelay: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? Color(onboardingHex: 0xF6DC7A)
                                : OnboardingPalette.ink.opacity(0.1)
                        )
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(OnboardingPalette.ink)
                        .scaleEffect(isSelected ? 1 : 0.3)
                        .opacity(isSelected ? 1 : 0)
                }
                .frame(width: 22, height: 22)

                Label {
                    Text(topic.name)
                } icon: {
                    Image(systemName: topic.symbol)
                        .accessibilityHidden(true)
                }
                .font(.body.weight(.semibold))
                .labelStyle(.titleOnly)
            }
            .foregroundStyle(isSelected ? Color.white : OnboardingPalette.ink)
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .frame(minHeight: 50)
            .background(
                Capsule()
                    .fill(
                        isSelected
                            ? OnboardingPalette.ink
                            : Color(onboardingHex: topic.color)
                    )
            )
            .shadow(
                color: isSelected ? OnboardingPalette.ink.opacity(0.25) : .clear,
                radius: 7,
                y: 4
            )
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.2), value: isSelected)
        .scaleEffect(isVisible ? 1 : 0.7)
        .opacity(isVisible ? 1 : 0)
        .animation(
            .spring(response: 0.45, dampingFraction: 0.65).delay(animationDelay),
            value: isVisible
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct OnboardingDoneSlide: View {
    let theme: OnboardingTheme
    let selectedTopicIdentifiers: Set<String>

    @State private var isVisible = false

    private var selectedTopics: [OnboardingTopic] {
        OnboardingTopic.all.filter {
            selectedTopicIdentifiers.contains($0.identifier)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            ZStack {
                Circle().fill(.white.opacity(0.07)).frame(width: 176, height: 176)
                Circle().fill(.white.opacity(0.12)).frame(width: 144, height: 144)
                Circle()
                    .fill(Color(onboardingHex: 0xF6F3E8))
                    .frame(width: 116, height: 116)
                Image(systemName: "checkmark")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(OnboardingPalette.accent)
            }
            .scaleEffect(isVisible ? 1 : 0.4)
            .opacity(isVisible ? 1 : 0)
            .animation(
                .spring(response: 0.6, dampingFraction: 0.6).delay(0.15),
                value: isVisible
            )
            .padding(.bottom, 26)
            .accessibilityHidden(true)

            OnboardingSlideCopy(
                theme: theme,
                kicker: "READY",
                title: "You’re all set",
                message: "Your first book is one tap away.",
                centered: true
            )

            OnboardingFlowLayout(spacing: 8) {
                if selectedTopics.isEmpty {
                    OnboardingSummaryChip(title: "All genres", color: 0xE6E3D6)
                } else {
                    ForEach(selectedTopics) { topic in
                        OnboardingSummaryChip(title: topic.name, color: topic.color)
                    }
                }
            }
            .padding(.top, 22)
            .padding(.horizontal, 28)
            .onboardingRise(isVisible, delay: 0.5)

            Spacer()
            Spacer()
        }
        .onAppear {
            isVisible = true
        }
    }
}

private struct OnboardingSummaryChip: View {
    let title: LocalizedStringResource
    let color: UInt32

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(OnboardingPalette.ink)
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color(onboardingHex: color)))
    }
}

private struct OnboardingConfettiView: View {
    private struct Piece: Identifiable {
        let id: Int
        let x: CGFloat
        let color: Color
        let drift: CGFloat
        let spin: Double
        let duration: Double
        let delay: Double
    }

    private static let colors: [Color] = [
        Color(onboardingHex: 0xF6DC7A),
        Color(onboardingHex: 0xF6F3E8),
        Color(onboardingHex: 0xC73B2B),
        Color(onboardingHex: 0x2F5A86),
        Color(onboardingHex: 0xA9B88A),
        Color(onboardingHex: 0xE9D49A)
    ]

    @State private var pieces: [Piece] = (0..<46).map { index in
        Piece(
            id: index,
            x: CGFloat.random(in: 0...1),
            color: colors[index % colors.count],
            drift: CGFloat.random(in: -70...70),
            spin: Double.random(in: -540...540),
            duration: Double.random(in: 2...3.6),
            delay: Double.random(in: 0...0.5)
        )
    }
    @State private var isFalling = false

    var body: some View {
        GeometryReader { geometry in
            ForEach(pieces) { piece in
                RoundedRectangle(cornerRadius: 2)
                    .fill(piece.color)
                    .frame(width: 9, height: 14)
                    .rotationEffect(.degrees(isFalling ? piece.spin : 0))
                    .position(
                        x: piece.x * geometry.size.width + (isFalling ? piece.drift : 0),
                        y: isFalling ? geometry.size.height + 40 : -20
                    )
                    .animation(
                        .easeIn(duration: piece.duration).delay(piece.delay),
                        value: isFalling
                    )
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            isFalling = true
        }
        .accessibilityHidden(true)
    }
}

#Preview("Onboarding") {
    OnboardingView()
        .environmentObject(AppCoordinator())
}

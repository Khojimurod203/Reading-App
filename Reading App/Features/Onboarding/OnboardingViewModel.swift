import Combine

// Holds the data for a single onboarding page
struct OnboardingPage {
    let imageName: String
    let title: String
    let subtitle: String
}

class OnboardingViewModel: ObservableObject {

    // Tracks which page the user is currently on (0 = first page)
    @Published var currentPage: Int = 0

    // All three onboarding pages defined in one place
    let pages: [OnboardingPage] = [
        OnboardingPage(
            imageName: "onboarding1",
            title: "Read deeper,\nnot just faster.",
            subtitle: "Welcome to your reading room – a calm, focused home for every book and document you care about."
        ),
        OnboardingPage(
            imageName: "onboarding2",
            title: "Bring your\nPDFs with you.",
            subtitle: "Import from Files or any app in a tap. Your documents land right beside your books, ready to read."
        ),
        OnboardingPage(
            imageName: "onboarding3",
            title: "Make every\nbook yours.",
            subtitle: "Highlight what matters, drop a bookmark, and add notes you can search across everything later."
        )
    ]

    // True when the user is on the last page (used to switch button label to "Get Started")
    var isLastPage: Bool {
        currentPage == pages.count - 1
    }

    // Moves to the next page
    func nextPage() {
        guard currentPage < pages.count - 1 else { return }
        currentPage += 1
    }
}

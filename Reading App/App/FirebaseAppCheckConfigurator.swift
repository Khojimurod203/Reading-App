import FirebaseCore

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck

private final class ProductionAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        if #available(iOS 14.0, *) {
            return AppAttestProvider(app: app)
        }
        return DeviceCheckProvider(app: app)
    }
}

enum FirebaseAppCheckConfigurator {
    static func configure() {
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(ProductionAppCheckProviderFactory())
        #endif
    }
}
#else
enum FirebaseAppCheckConfigurator {
    static func configure() {
        // Add the FirebaseAppCheck package product to activate App Check.
    }
}
#endif

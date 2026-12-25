// CarPlay exists on the iPhone only; the Mac build carries neither the scene
// nor the entitlement (Hissi/HissiMac.entitlements).
#if canImport(CarPlay) && !targetEnvironment(macCatalyst)
import CarPlay
import UIKit

// Named in Info.plist (UIApplicationSceneManifest). The system creates it when
// Hissi opens in the car, also when the app isn't running on the iPhone; the
// SwiftUI window scene is then never built.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CarPlayController?

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        controller = CarPlayController(scene: templateApplicationScene, interfaceController: interfaceController)
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        controller?.stop()
        controller = nil
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        controller?.start()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        controller?.stop()
    }
}
#endif

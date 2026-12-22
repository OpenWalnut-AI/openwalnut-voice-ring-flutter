import Flutter
import UIKit
@main
@objc class AppDelegate: FlutterAppDelegate {
  let runtime = FlutterEngine(name:"probe")
  override func application(_ application: UIApplication,didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    runtime.run()
    GeneratedPluginRegistrant.register(with:runtime)
    return super.application(application,didFinishLaunchingWithOptions:launchOptions)
  }
  override func application(_ application:UIApplication,configurationForConnecting session:UISceneSession,options:UIScene.ConnectionOptions)->UISceneConfiguration {
    let c=UISceneConfiguration(name:nil,sessionRole:session.role)
    c.delegateClass=ProbeScene.self
    return c
  }
}
class ProbeScene: UIResponder, UIWindowSceneDelegate {
  var window:UIWindow?
  func scene(_ scene:UIScene,willConnectTo session:UISceneSession,options:UIScene.ConnectionOptions) {
    window=UIWindow(windowScene:scene as! UIWindowScene)
    window?.rootViewController=FlutterViewController(engine:(UIApplication.shared.delegate as! AppDelegate).runtime,nibName:nil,bundle:nil)
    window?.makeKeyAndVisible()
  }
}
